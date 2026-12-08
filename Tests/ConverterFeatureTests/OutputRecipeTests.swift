import AVFoundation
import RokuonCore
import Testing

@testable import ConverterFeature

/// What the converter gives the AAC encoder to write with. The encoder's answers to "which bit rates do you take" are
/// given by each test, so none of this depends on this system's tables: the system's own are tried by the conversions
/// in `AudioFileConversionEngineTests`.
struct OutputRecipeTests {
    /// The settings of an AAC output for a source at `sampleRate` with `channels`, with the encoder answering `answer`.
    private func aacSettings(
        sampleRate: Double,
        channels: Int,
        answer: (_ sampleRate: Double, _ channels: Int) -> [Int]?,
    ) throws -> [String: Any] {
        try settings(of: .m4aAAC, sampleRate: sampleRate, channels: channels, answer: answer)
    }

    private func settings(
        of format: ConversionFormat,
        sampleRate: Double,
        channels: Int,
        answer: (_ sampleRate: Double, _ channels: Int) -> [Int]?,
    ) throws -> [String: Any] {
        let source = AudioFileInfo(
            duration: 1,
            sampleRate: sampleRate,
            channelCount: channels,
            formatName: "WAV",
            bitDepth: 16,
        )
        let recipe = OutputRecipe(format: format, plan: ConversionPlan.make(for: format, source: source))
        let sourceFormat = try #require(
            AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: AVAudioChannelCount(channels))
        )
        return try recipe.settings(forSourceFormat: sourceFormat, sourceName: "a.wav", acceptedBitRates: answer)
    }

    // MARK: What the encoder is asked

    /// The encoder is asked at the rate the file is written at, which for AAC is not always the source's, and with the
    /// channels of the source.
    @Test func theEncoderIsAskedAtTheRateTheFileIsWrittenAtAndWithTheChannelsOfTheSource() throws {
        var asked: [[Double]] = []
        let settings = try aacSettings(sampleRate: 37_800, channels: 2) { rate, channels in
            asked.append([rate, Double(channels)])
            return [64_000, 128_000, 256_000]
        }

        #expect(asked == [[44_100, 2]])
        #expect(settings[AVSampleRateKey] as? Double == 44_100)
        #expect(settings[AVNumberOfChannelsKey] as? Int == 2)
        #expect(settings[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
    }

    /// Only AAC has a list of bit rates to ask for.
    @Test(arguments: [ConversionFormat.wav, .aiff, .appleLossless, .flac])
    func theOtherFormatsDoNotAskTheEncoder(format: ConversionFormat) throws {
        var asked = 0
        let settings = try settings(of: format, sampleRate: 44_100, channels: 2) { _, _ in
            asked += 1
            return nil
        }

        #expect(asked == 0)
        #expect(settings[AVEncoderBitRateKey] == nil)
    }

    // MARK: The bit rate

    /// The plan's rates are 128 kbps for one channel and 256 kbps for two.
    @Test func theBitRateOfThePlanIsKeptWhereTheEncoderTakesIt() throws {
        let mono = try aacSettings(sampleRate: 44_100, channels: 1) { _, _ in [32_000, 64_000, 128_000, 256_000] }
        let stereo = try aacSettings(sampleRate: 44_100, channels: 2) { _, _ in [64_000, 192_000, 256_000, 320_000] }

        #expect(mono[AVEncoderBitRateKey] as? Int == 128_000)
        #expect(stereo[AVEncoderBitRateKey] as? Int == 256_000)
    }

    /// A low sample rate has short lists, all below the plan's rate.
    @Test func otherwiseItIsTheHighestTheEncoderTakesAtOrBelowIt() throws {
        let mono = try aacSettings(sampleRate: 8_000, channels: 1) { _, _ in [8_000, 12_000, 24_000, 20_000, 16_000] }
        let stereo = try aacSettings(sampleRate: 8_000, channels: 2) { _, _ in [32_000, 128_000, 96_000, 48_000] }
        let aboveTheWanted = try aacSettings(sampleRate: 8_000, channels: 1) { _, _ in [64_000, 96_000, 160_000] }

        #expect(mono[AVEncoderBitRateKey] as? Int == 24_000)
        #expect(stereo[AVEncoderBitRateKey] as? Int == 128_000)
        #expect(aboveTheWanted[AVEncoderBitRateKey] as? Int == 96_000)
    }

    /// The converter's own last resort when the encoder takes nothing at or below the bit rate that is wanted: the
    /// lowest one it does take, so that the file can be written at all.
    @Test func whenTheEncoderTakesNothingAtOrBelowTheWantedBitRateItsLowestIsUsed() throws {
        let settings = try aacSettings(sampleRate: 8_000, channels: 1) { _, _ in [192_000, 160_000, 256_000] }

        #expect(settings[AVEncoderBitRateKey] as? Int == 160_000)
    }

    /// The converter's own last resort when the encoder cannot be asked: the wanted bit rate goes to the writer as it
    /// is, which takes it or refuses it, and no other number is guessed.
    @Test func whenTheEncoderCannotBeAskedTheWantedBitRateIsGivenAsItIs() throws {
        let noAnswer = try aacSettings(sampleRate: 8_000, channels: 1) { _, _ in nil }
        let emptyAnswer = try aacSettings(sampleRate: 8_000, channels: 2) { _, _ in [] }

        #expect(noAnswer[AVEncoderBitRateKey] as? Int == 128_000)
        #expect(emptyAnswer[AVEncoderBitRateKey] as? Int == 256_000)
    }
}
