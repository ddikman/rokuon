import AVFoundation
import Foundation

/// What the output file needs: the settings that `AVAudioFile` writes it with, and the sample type the audio is handed
/// to it in. FLAC takes its bit depth from that type, not from the settings: 16 bits from 16-bit integers, 24 bits
/// from 32-bit floats, which hold 24 bits exactly. Apple Lossless does the same, and AAC takes floats whatever it was.
nonisolated struct OutputRecipe {
    let format: ConversionFormat
    let plan: ConversionPlan

    /// The sample type the source is read in and the output is written from.
    var clientFormat: AVAudioCommonFormat {
        plan.bitDepth == 16 ? .pcmFormatInt16 : .pcmFormatFloat32
    }

    /// The rate the file is written at. It is the plan's, except for AAC, whose encoder only has some rates: the
    /// source is resampled up to the next one, so nothing it holds is cut off.
    ///
    /// Nothing is written below 8 kHz, in any of the five formats: `AVAudioFile` raises a lower rate to 8 kHz on its
    /// own, and this recipe does not stand in its way. A source below 8 kHz (a 4 kHz recording of speech, say) comes
    /// out at 8 kHz and lasts as long as it did. `ChunkReader` resamples it, because the file it is written to then has
    /// another rate than the file it is read from. The plan keeps the source's rate and knows nothing of this floor.
    var sampleRate: Double {
        switch format {
        case .m4aAAC: AACEncoder.sampleRate(atLeast: plan.sampleRate)
        case .wav, .aiff, .appleLossless, .flac: plan.sampleRate
        }
    }

    /// The settings for the file, with the source's channel layout when there are more than two channels, so the
    /// channels keep their place and their labels.
    ///
    /// `acceptedBitRates` is the encoder's answer to "which bit rates do you take" at a sample rate and channel count,
    /// the system's by default, so that a test can try what the settings do with any answer.
    func settings(
        forSourceFormat sourceFormat: AVAudioFormat,
        sourceName: String,
        acceptedBitRates: (_ sampleRate: Double, _ channels: Int) -> [Int]? = AACEncoder.acceptedBitRates,
    ) throws -> [String: Any] {
        var settings = formatSettings(acceptedBitRates: acceptedBitRates)
        if plan.channelCount > 2 {
            guard let layout = sourceFormat.settings[AVChannelLayoutKey] else {
                throw ConversionError.unsupportedLayout(sourceName)
            }
            settings[AVChannelLayoutKey] = layout
        }
        return settings
    }

    private func formatSettings(acceptedBitRates: (_ sampleRate: Double, _ channels: Int) -> [Int]?) -> [String: Any] {
        var settings: [String: Any] = [
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: plan.channelCount,
        ]
        switch format {
        case .wav:
            settings.merge(pcmSettings(bigEndian: false)) { _, new in new }
        case .aiff:
            settings.merge(pcmSettings(bigEndian: true)) { _, new in new }
        case .m4aAAC:
            settings[AVFormatIDKey] = kAudioFormatMPEG4AAC
            if let wanted = plan.bitRate {
                settings[AVEncoderBitRateKey] = AACEncoder.bitRate(
                    closestTo: wanted,
                    accepted: acceptedBitRates(sampleRate, plan.channelCount),
                )
            }
        case .appleLossless:
            settings[AVFormatIDKey] = kAudioFormatAppleLossless
            settings[AVEncoderBitDepthHintKey] = plan.bitDepth
        case .flac:
            settings[AVFormatIDKey] = kAudioFormatFLAC
        }
        return settings
    }

    private func pcmSettings(bigEndian: Bool) -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: plan.bitDepth ?? 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: bigEndian,
            AVLinearPCMIsNonInterleaved: false,
        ]
    }
}

/// What the AAC encoder takes. It writes only the sample rates of the MPEG-4 standard, and each rate and channel count
/// has a list of bit rates of its own, which the encoder reports. Asking for a rate that is not on its list fails, and
/// the plan's 128 and 256 kbps are above the list for the low sample rates.
private nonisolated enum AACEncoder {
    private static let sampleRates: [Double] = [
        8_000, 11_025, 12_000, 16_000, 22_050, 24_000, 32_000, 44_100, 48_000,
    ]

    /// The lowest rate the encoder has that is not below `rate`; the highest one for anything above them all.
    static func sampleRate(atLeast rate: Double) -> Double {
        sampleRates.first { $0 >= rate } ?? sampleRates.last ?? rate
    }

    /// `wanted` when the encoder takes it, otherwise the highest rate it takes that is not above it, otherwise its
    /// lowest. Where the encoder cannot say, `wanted` is left to the writer to accept or refuse.
    static func bitRate(closestTo wanted: Int, accepted: [Int]?) -> Int {
        guard let accepted, !accepted.isEmpty else {
            return wanted
        }
        if accepted.contains(wanted) { return wanted }
        return accepted.filter { $0 <= wanted }.max() ?? accepted.min() ?? wanted
    }

    static func acceptedBitRates(sampleRate: Double, channels channelCount: Int) -> [Int]? {
        guard
            let channels = AVAudioChannelCount(exactly: channelCount),
            let input = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: sampleRate,
                channels: channels,
                interleaved: false,
            ),
            let output = AVAudioFormat(settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channelCount,
            ]),
            let converter = AVAudioConverter(from: input, to: output)
        else {
            return nil
        }
        return converter.applicableEncodeBitRates?.map(\.intValue)
    }
}
