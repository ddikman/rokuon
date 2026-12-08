import AVFoundation
import RecorderFeature
import Testing

struct CaptureSettingsTests {
    @Test func wav() {
        let settings = CaptureSettings.audioSettings(for: .wav, sampleRate: 48_000, channels: 1)

        #expect(settings[AVFormatIDKey] as? AudioFormatID == kAudioFormatLinearPCM)
        #expect(settings[AVLinearPCMBitDepthKey] as? Int == 16)
        #expect(settings[AVLinearPCMIsFloatKey] as? Bool == false)
        #expect(settings[AVLinearPCMIsBigEndianKey] as? Bool == false)
        #expect(settings[AVLinearPCMIsNonInterleaved] as? Bool == false)
        #expect(settings[AVSampleRateKey] as? Double == 48_000)
        #expect(settings[AVNumberOfChannelsKey] as? Int == 1)
        #expect(CaptureSettings.fileType(for: .wav) == .wav)
    }

    /// A WAV keeps the device's own rate and channels, whatever they are.
    @Test(arguments: [(44_100.0, 2), (96_000.0, 2), (16_000.0, 1)])
    func wavKeepsTheDevicesRateAndChannels(sampleRate: Double, channels: Int) {
        let settings = CaptureSettings.audioSettings(for: .wav, sampleRate: sampleRate, channels: channels)

        #expect(settings[AVSampleRateKey] as? Double == sampleRate)
        #expect(settings[AVNumberOfChannelsKey] as? Int == channels)
    }

    @Test func m4a() {
        let mono = CaptureSettings.audioSettings(for: .m4a, sampleRate: 48_000, channels: 1)
        #expect(mono[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
        #expect(mono[AVEncoderBitRateKey] as? Int == 128_000)
        #expect(mono[AVSampleRateKey] as? Double == 48_000)
        #expect(mono[AVNumberOfChannelsKey] as? Int == 1)

        let stereo = CaptureSettings.audioSettings(for: .m4a, sampleRate: 44_100, channels: 2)
        #expect(stereo[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
        #expect(stereo[AVEncoderBitRateKey] as? Int == 192_000)
        #expect(stereo[AVSampleRateKey] as? Double == 44_100)
        #expect(stereo[AVNumberOfChannelsKey] as? Int == 2)

        #expect(CaptureSettings.fileType(for: .m4a) == .m4a)
    }

    /// AAC is capped at 48 kHz, and only a higher rate is touched.
    @Test(arguments: [(96_000.0, 48_000.0), (192_000.0, 48_000.0), (48_000.0, 48_000.0), (22_050.0, 22_050.0)])
    func m4aCapsTheSampleRateAt48Kilohertz(deviceRate: Double, expected: Double) {
        let settings = CaptureSettings.audioSettings(for: .m4a, sampleRate: deviceRate, channels: 2)

        #expect(settings[AVSampleRateKey] as? Double == expected)
    }
}
