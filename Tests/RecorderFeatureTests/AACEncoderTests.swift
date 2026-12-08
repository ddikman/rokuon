import AVFoundation
import Testing

@testable import RecorderFeature

/// The rules that choose the settings of an M4A from what the encoder takes. They run on the answers the encoder can
/// give, so none of them depends on this system's tables: the system's own are tried in `CaptureSettingsTests`.
struct AACEncoderTests {
    // MARK: The sample rate

    @Test func aacHasTheRatesOfTheStandardFrom8To48Kilohertz() {
        #expect(AACEncoder.sampleRates == [8_000, 11_025, 12_000, 16_000, 22_050, 24_000, 32_000, 44_100, 48_000])
    }

    @Test(arguments: [
        (8_000.0, 8_000.0), (12_000.0, 12_000.0), (44_100.0, 44_100.0), (48_000.0, 48_000.0),
        (1.0, 8_000.0), (7_999.0, 8_000.0), (8_001.0, 11_025.0), (11_026.0, 12_000.0), (37_800.0, 44_100.0),
        (44_101.0, 48_000.0), (48_001.0, 48_000.0), (96_000.0, 48_000.0), (1_000_000.0, 48_000.0),
    ])
    func theRateIsTheDevicesWhenAACHasItAndOtherwiseTheNextOneUp(deviceRate: Double, expected: Double) {
        #expect(AACEncoder.sampleRate(for: deviceRate) == expected)
    }

    @Test(arguments: [0.0, -44_100.0, Double.nan, Double.infinity, -Double.infinity])
    func aRateThatIsNotARateGets48Kilohertz(deviceRate: Double) {
        #expect(AACEncoder.sampleRate(for: deviceRate) == 48_000)
    }

    // MARK: The bit rate

    @Test func theSpecsBitRateIsKeptWhereTheEncoderTakesIt() {
        #expect(AACEncoder.bitRate(preferred: 128_000, accepted: [32_000, 64_000, 128_000, 256_000]) == 128_000)
        #expect(AACEncoder.bitRate(preferred: 192_000, accepted: [64_000, 192_000, 320_000]) == 192_000)
    }

    /// A headset microphone's rates have short lists, all below the spec's rate.
    @Test func otherwiseItIsTheHighestTheEncoderTakes() {
        #expect(AACEncoder.bitRate(preferred: 128_000, accepted: [8_000, 12_000, 16_000, 20_000, 24_000]) == 24_000)
        #expect(AACEncoder.bitRate(preferred: 192_000, accepted: [32_000, 128_000, 96_000, 48_000]) == 128_000)
    }

    /// The spec's rate is a ceiling: one the encoder lists above it is not chosen, even when the spec's is missing.
    @Test func aBitRateAboveTheSpecIsNeverChosen() {
        #expect(AACEncoder.bitRate(preferred: 128_000, accepted: [64_000, 96_000, 160_000, 256_000]) == 96_000)
        #expect(AACEncoder.bitRate(preferred: 128_000, accepted: [160_000, 256_000]) == nil)
    }

    /// No number is guessed: without an answer the encoder is left to use its own.
    @Test func withoutAnAnswerTheBitRateIsLeftOut() {
        #expect(AACEncoder.bitRate(preferred: 128_000, accepted: nil) == nil)
        #expect(AACEncoder.bitRate(preferred: 128_000, accepted: []) == nil)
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

    @Test func theBitRateIsOneTheEncoderTakesWhateverItSays() {
        let settings = CaptureSettings.audioSettings(for: .m4a, sampleRate: 16_000, channels: 1) { _, _ in
            [12_000, 24_000, 40_000]
        }

        #expect(settings[AVEncoderBitRateKey] as? Int == 40_000)
    }

    @Test func whenTheEncoderCannotBeAskedNoBitRateIsGiven() {
        let settings = CaptureSettings.audioSettings(for: .m4a, sampleRate: 16_000, channels: 1) { _, _ in nil }

        #expect(settings[AVEncoderBitRateKey] == nil)
        #expect(settings[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
        #expect(settings[AVSampleRateKey] as? Double == 16_000)
        #expect(settings[AVNumberOfChannelsKey] as? Int == 1)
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

    // MARK: The system's encoder

    /// The one question that is put to the system: it answers for a rate AAC has, and cannot for one it has not.
    @Test func theSystemsEncoderListsBitRatesForARateAACHas() throws {
        let listed = try #require(AACEncoder.acceptedBitRates(sampleRate: 44_100, channels: 2))

        #expect(!listed.isEmpty)
        #expect(listed.contains(192_000))
    }

    @Test(arguments: [0, -1, 3, 8])
    func theSystemsEncoderIsNotAskedForChannelCountsItCannotDescribe(channels: Int) {
        #expect(AACEncoder.acceptedBitRates(sampleRate: 44_100, channels: channels) == nil)
    }
}
