import AVFoundation
import Testing

@testable import RecorderFeature

/// The rate and channels a recording is written at, from what the microphone says it offers.
struct CaptureFormatTests {
    @Test func whatTheMicrophoneOffersIsUsed() {
        let format = CaptureFormat(sampleRate: 44_100, channels: 2)
        #expect(format.sampleRate == 44_100)
        #expect(format.channels == 2)
    }

    @Test func aMicrophoneThatSaysNothingGetsTheFallback() {
        let format = CaptureFormat(sampleRate: nil, channels: nil)
        #expect(format.sampleRate == CaptureFormat.fallbackSampleRate)
        #expect(format.channels == 1)
        #expect(CaptureFormat.fallbackSampleRate == 48_000)
    }

    @Test(arguments: [0.0, -44_100.0, Double.nan, Double.infinity, -Double.infinity])
    func anUnusableRateGetsTheFallback(rate: Double) {
        #expect(CaptureFormat(sampleRate: rate, channels: 1).sampleRate == CaptureFormat.fallbackSampleRate)
    }

    /// The rate is the microphone's own. Capping it for AAC is `CaptureSettings`' job, so WAV keeps a fast one.
    @Test func aFastMicrophoneKeepsItsRate() {
        #expect(CaptureFormat(sampleRate: 96_000, channels: 2).sampleRate == 96_000)
    }

    @Test(arguments: [0, -1, -8])
    func fewerThanOneChannelMeansMono(channels: Int) {
        #expect(CaptureFormat(sampleRate: 48_000, channels: channels).channels == 1)
    }

    /// More than stereo would need a channel layout in the settings, which the settings do not carry: AVFoundation
    /// cannot describe such a format from them. The app records mono or stereo.
    @Test(arguments: [3, 4, 6, 8, 32])
    func moreThanTwoChannelsMeansStereo(channels: Int) {
        #expect(CaptureFormat(sampleRate: 48_000, channels: channels).channels == 2)
    }

    /// What the format asks of AVFoundation is a format AVFoundation can describe.
    @Test(arguments: RecordingFormat.allCases, [1, 2, 4, 8])
    func theSettingsMadeFromAFormatAreSettingsAVFoundationUnderstands(recording: RecordingFormat, offered: Int) {
        let format = CaptureFormat(sampleRate: 48_000, channels: offered)
        let settings = CaptureSettings.audioSettings(
            for: recording,
            sampleRate: format.sampleRate,
            channels: format.channels,
        )
        #expect(AVAudioFormat(settings: settings) != nil)
    }
}
