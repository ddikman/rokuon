import AVFoundation
import Testing

@testable import RecorderFeature

/// The recorder's own part of the settings of an M4A: what it does with the answers of the encoder. The answers are
/// given by each test, so none of this depends on this system's tables. What the encoder takes is `AACEncoding`'s, and
/// is tried in `RokuonCoreTests`; the system's own tables are tried in `CaptureSettingsTests`.
struct M4ASettingsTests {
    // MARK: The sample rate

    @Test(arguments: [
        (8_000.0, 8_000.0), (12_000.0, 12_000.0), (44_100.0, 44_100.0), (48_000.0, 48_000.0),
        (1.0, 8_000.0), (7_999.0, 8_000.0), (8_001.0, 11_025.0), (11_026.0, 12_000.0), (37_800.0, 44_100.0),
        (44_101.0, 48_000.0), (48_001.0, 48_000.0), (96_000.0, 48_000.0), (1_000_000.0, 48_000.0),
    ])
    func theRateIsTheDevicesWhenAACHasItAndOtherwiseTheNextOneUp(deviceRate: Double, expected: Double) {
        #expect(CaptureSettings.m4aSampleRate(for: deviceRate) == expected)
    }

    /// The recorder's own last resort for the rate: a rate that is not a rate gets the highest one.
    @Test(arguments: [0.0, -44_100.0, Double.nan, Double.infinity, -Double.infinity])
    func aRateThatIsNotARateGets48Kilohertz(deviceRate: Double) {
        #expect(CaptureSettings.m4aSampleRate(for: deviceRate) == 48_000)
    }

    // MARK: The settings

    @Test func theEncoderIsAskedAtTheRateTheFileIsWrittenAtAndWithTheChannelsOfTheRecording() {
        var asked: [[Double]] = []
        let settings = CaptureSettings.audioSettings(for: .m4a, sampleRate: 37_800, channels: 2) { rate, channels in
            asked.append([rate, Double(channels)])
            return [64_000, 128_000, 192_000]
        }

        #expect(asked == [[44_100, 2]])
        #expect(settings[AVSampleRateKey] as? Double == 44_100)
        #expect(settings[AVEncoderBitRateKey] as? Int == 192_000)
    }

    /// The spec's rates are 128 kbps for one channel and 192 kbps for two.
    @Test func theSpecsBitRateIsKeptWhereTheEncoderTakesIt() {
        let mono = CaptureSettings.audioSettings(for: .m4a, sampleRate: 44_100, channels: 1) { _, _ in
            [32_000, 64_000, 128_000, 256_000]
        }
        let stereo = CaptureSettings.audioSettings(for: .m4a, sampleRate: 44_100, channels: 2) { _, _ in
            [64_000, 192_000, 320_000]
        }

        #expect(mono[AVEncoderBitRateKey] as? Int == 128_000)
        #expect(stereo[AVEncoderBitRateKey] as? Int == 192_000)
    }

    @Test func theBitRateIsOneTheEncoderTakesWhateverItSays() {
        let settings = CaptureSettings.audioSettings(for: .m4a, sampleRate: 16_000, channels: 1) { _, _ in
            [12_000, 24_000, 40_000]
        }

        #expect(settings[AVEncoderBitRateKey] as? Int == 40_000)
    }

    /// The recorder's own last resort when the encoder takes nothing at or below the spec's bit rate: no bit rate is
    /// given and the encoder uses its own, so that the recording starts. None above the spec's is chosen.
    @Test func whenTheEncoderTakesNothingAtOrBelowTheSpecsBitRateNoBitRateIsGiven() {
        let settings = CaptureSettings.audioSettings(for: .m4a, sampleRate: 16_000, channels: 1) { _, _ in
            [160_000, 256_000]
        }

        #expect(settings[AVEncoderBitRateKey] == nil)
        #expect(settings[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
        #expect(settings[AVSampleRateKey] as? Double == 16_000)
        #expect(settings[AVNumberOfChannelsKey] as? Int == 1)
    }

    /// The recorder's own last resort when the encoder cannot be asked: no number is guessed, and the encoder is left
    /// to use its own.
    @Test func whenTheEncoderCannotBeAskedNoBitRateIsGiven() {
        let noAnswer = CaptureSettings.audioSettings(for: .m4a, sampleRate: 16_000, channels: 1) { _, _ in nil }
        let emptyAnswer = CaptureSettings.audioSettings(for: .m4a, sampleRate: 16_000, channels: 1) { _, _ in [] }

        for settings in [noAnswer, emptyAnswer] {
            #expect(settings[AVEncoderBitRateKey] == nil)
            #expect(settings[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
            #expect(settings[AVSampleRateKey] as? Double == 16_000)
            #expect(settings[AVNumberOfChannelsKey] as? Int == 1)
        }
    }

    /// A WAV has no encoder to ask.
    @Test func aWavDoesNotAskTheEncoder() {
        var asked = 0
        _ = CaptureSettings.audioSettings(for: .wav, sampleRate: 16_000, channels: 1) { _, _ in
            asked += 1
            return nil
        }

        #expect(asked == 0)
    }
}
