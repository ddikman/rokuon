import AVFoundation

/// What the system's AAC encoder takes, for the settings of an M4A recording.
///
/// The encoder writes only the sample rates of the MPEG-4 standard, and each rate and channel count has a list of bit
/// rates of its own. A rate or bit rate that is not on its list fails when the file is made, and that is too late for
/// a recording: it would not start. So the settings are chosen from what it takes.
nonisolated enum AACEncoder {
    /// The rates the encoder writes, from 8 to 48 kHz. A faster microphone is written at the highest of them.
    static let sampleRates: [Double] = [8_000, 11_025, 12_000, 16_000, 22_050, 24_000, 32_000, 44_100, 48_000]

    /// The rate an M4A is written at for a microphone that runs at `deviceRate`: its own when AAC has it, otherwise the
    /// lowest AAC rate that is not below it, and the highest AAC rate for anything faster. A rate that is not a rate
    /// gets the highest too, which is what the built-in microphones run at.
    static func sampleRate(for deviceRate: Double) -> Double {
        guard deviceRate.isFinite, deviceRate > 0 else { return highestSampleRate }
        return sampleRates.first { $0 >= deviceRate } ?? highestSampleRate
    }

    /// The bit rate to ask for: `preferred` when the encoder takes it, otherwise the highest rate it takes that is
    /// below it. `nil` leaves the bit rate out, and the encoder uses its own: when the encoder could not be asked, and
    /// when it takes nothing below `preferred`. No number is guessed, and none above `preferred` is chosen.
    static func bitRate(preferred: Int, accepted: [Int]?) -> Int? {
        guard let accepted, !accepted.isEmpty else { return nil }
        if accepted.contains(preferred) {
            return preferred
        }
        return accepted.filter { $0 < preferred }.max()
    }

    /// The bit rates the system's encoder takes for `channels` at `sampleRate`, or `nil` when it cannot say. Asking
    /// makes a converter in memory: it needs no microphone and writes nothing.
    static func acceptedBitRates(sampleRate: Double, channels: Int) -> [Int]? {
        guard
            channels > 0,
            let channelCount = AVAudioChannelCount(exactly: channels),
            let input = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: sampleRate,
                channels: channelCount,
                interleaved: false,
            ),
            let output = AVAudioFormat(settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channels,
            ]),
            let converter = AVAudioConverter(from: input, to: output)
        else {
            return nil
        }
        return converter.applicableEncodeBitRates?.map(\.intValue)
    }

    private static let highestSampleRate = 48_000.0
}
