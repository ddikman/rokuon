import AVFoundation

/// What the capture engine asks AVFoundation to write: the audio settings and the file type of each format.
public nonisolated enum CaptureSettings {
    /// AAC is encoded at up to this rate; a faster microphone is resampled down to it.
    private static let maximumAACSampleRate = 48_000.0

    /// The settings for `AVCaptureAudioFileOutput.audioSettings`, given the microphone's own rate and channel count.
    ///
    /// WAV is 16-bit linear PCM at that rate and those channels. M4A is AAC-LC at 128 kbps for one channel and
    /// 192 kbps for more, with the rate capped at 48 kHz.
    public static func audioSettings(
        for format: RecordingFormat,
        sampleRate: Double,
        channels: Int,
    ) -> [String: any Sendable] {
        switch format {
        case .wav:
            [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channels,
            ]
        case .m4a:
            [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: min(sampleRate, maximumAACSampleRate),
                AVNumberOfChannelsKey: channels,
                AVEncoderBitRateKey: channels == 1 ? 128_000 : 192_000,
            ]
        }
    }

    /// The container `AVCaptureAudioFileOutput` writes for a format.
    public static func fileType(for format: RecordingFormat) -> AVFileType {
        switch format {
        case .wav: .wav
        case .m4a: .m4a
        }
    }
}
