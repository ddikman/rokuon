import AVFoundation
import RokuonCore

/// What the capture engine asks AVFoundation to write: the audio settings and the file type of each format.
public nonisolated enum CaptureSettings {
    /// The settings for `AVCaptureAudioFileOutput.audioSettings`, given the microphone's own rate and channel count.
    ///
    /// WAV is 16-bit linear PCM at that rate and those channels. M4A is AAC-LC at 128 kbps for one channel and
    /// 192 kbps for two, written at the microphone's rate when AAC has it, otherwise at the lowest AAC rate above it,
    /// and never above 48 kHz. Where the system's encoder does not take that bit rate at that rate and channel count,
    /// which low rates such as a headset microphone's 16 kHz do not, the highest bit rate it takes below it is used;
    /// and when it takes none below it, or cannot be asked, no bit rate is given and the encoder uses its own. So every
    /// dictionary, for any positive sample rate and one or two channels, is one the encoder opens a file with.
    public static func audioSettings(
        for format: RecordingFormat,
        sampleRate: Double,
        channels: Int,
    ) -> [String: any Sendable] {
        audioSettings(
            for: format,
            sampleRate: sampleRate,
            channels: channels,
            acceptedBitRates: AACEncoding.acceptedBitRates,
        )
    }

    /// The same, with the encoder's answer to "which bit rates do you take" given by `acceptedBitRates` instead of
    /// the system's, so that a test can try what the settings do with any answer.
    static func audioSettings(
        for format: RecordingFormat,
        sampleRate: Double,
        channels: Int,
        acceptedBitRates: (_ sampleRate: Double, _ channels: Int) -> [Int]?,
    ) -> [String: any Sendable] {
        switch format {
        case .wav:
            return [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channels,
            ]
        case .m4a:
            let rate = m4aSampleRate(for: sampleRate)
            var settings: [String: any Sendable] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: rate,
                AVNumberOfChannelsKey: channels,
            ]
            let preferred = channels == 1 ? 128_000 : 192_000
            // The recorder's last resort: no bit rate in the settings, and the encoder uses its own, when it takes none
            // at or below `preferred` and when it could not be asked. No number is guessed, and the recording starts.
            if let bitRate = AACEncoding.bitRate(atMost: preferred, accepted: acceptedBitRates(rate, channels)) {
                settings[AVEncoderBitRateKey] = bitRate
            }
            return settings
        }
    }

    /// The rate an M4A is written at for a microphone that runs at `deviceRate`: its own when AAC has it, otherwise the
    /// lowest AAC rate that is not below it, and the highest AAC rate for anything faster.
    static func m4aSampleRate(for deviceRate: Double) -> Double {
        // The recorder's last resort: a rate that is not a rate gets the highest too, which is what the built-in
        // microphones run at.
        guard deviceRate.isFinite, deviceRate > 0 else { return AACEncoding.highestSampleRate }
        return AACEncoding.sampleRate(atLeast: deviceRate)
    }

    /// The container `AVCaptureAudioFileOutput` writes for a format.
    public static func fileType(for format: RecordingFormat) -> AVFileType {
        switch format {
        case .wav: .wav
        case .m4a: .m4a
        }
    }
}
