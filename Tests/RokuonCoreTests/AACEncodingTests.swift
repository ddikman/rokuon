import RokuonCore
import Testing

/// What the system's AAC encoder takes, the part the recorder and the converter share. The rules run on the answers the
/// encoder can give, so none of them depends on this system's tables: the system's own are asked at the end.
struct AACEncodingTests {
    // MARK: The sample rate

    @Test func aacHasTheRatesOfTheStandardFrom8To48Kilohertz() {
        #expect(AACEncoding.sampleRates == [8_000, 11_025, 12_000, 16_000, 22_050, 24_000, 32_000, 44_100, 48_000])
    }

    @Test func theHighestRateIsTheHighestOfThem() {
        #expect(AACEncoding.highestSampleRate == 48_000)
        #expect(AACEncoding.highestSampleRate == AACEncoding.sampleRates.max())
    }

    @Test(arguments: [
        (8_000.0, 8_000.0), (12_000.0, 12_000.0), (44_100.0, 44_100.0), (48_000.0, 48_000.0),
        (1.0, 8_000.0), (7_999.0, 8_000.0), (8_001.0, 11_025.0), (11_026.0, 12_000.0), (37_800.0, 44_100.0),
        (44_101.0, 48_000.0), (48_001.0, 48_000.0), (96_000.0, 48_000.0), (1_000_000.0, 48_000.0),
    ])
    func theRateIsTheGivenOneWhenAACHasItAndOtherwiseTheNextOneUp(rate: Double, expected: Double) {
        #expect(AACEncoding.sampleRate(atLeast: rate) == expected)
    }

    /// Nothing is below a number that is not one, so it gets the highest rate. Each feature settles for itself what a
    /// rate that is not a rate means before it asks.
    @Test(arguments: [Double.nan, Double.infinity])
    func aRateThatIsNotANumberOrIsEndlessGetsTheHighestRate(rate: Double) {
        #expect(AACEncoding.sampleRate(atLeast: rate) == 48_000)
    }

    @Test(arguments: [0.0, -44_100.0, -Double.infinity])
    func aRateBelowEveryRateGetsTheLowestRate(rate: Double) {
        #expect(AACEncoding.sampleRate(atLeast: rate) == 8_000)
    }

    // MARK: The bit rate

    @Test func theWantedBitRateIsKeptWhereTheEncoderTakesIt() {
        #expect(AACEncoding.bitRate(atMost: 128_000, accepted: [32_000, 64_000, 128_000, 256_000]) == 128_000)
        #expect(AACEncoding.bitRate(atMost: 192_000, accepted: [64_000, 192_000, 320_000]) == 192_000)
    }

    /// A headset microphone's rates have short lists, all below the wanted rate.
    @Test func otherwiseItIsTheHighestTheEncoderTakesBelowIt() {
        #expect(AACEncoding.bitRate(atMost: 128_000, accepted: [8_000, 12_000, 16_000, 20_000, 24_000]) == 24_000)
        #expect(AACEncoding.bitRate(atMost: 192_000, accepted: [32_000, 128_000, 96_000, 48_000]) == 128_000)
    }

    /// The wanted rate is a ceiling: one the encoder lists above it is not chosen, even when the wanted one is missing.
    /// When the encoder lists nothing at or below it there is no answer, and what to do then is the caller's to settle.
    @Test func aBitRateAboveTheWantedOneIsNeverChosen() {
        #expect(AACEncoding.bitRate(atMost: 128_000, accepted: [64_000, 96_000, 160_000, 256_000]) == 96_000)
        #expect(AACEncoding.bitRate(atMost: 128_000, accepted: [160_000, 256_000]) == nil)
    }

    /// No number is guessed: when the encoder could not be asked there is no answer either.
    @Test func withoutAnAnswerFromTheEncoderThereIsNoBitRate() {
        #expect(AACEncoding.bitRate(atMost: 128_000, accepted: nil) == nil)
        #expect(AACEncoding.bitRate(atMost: 128_000, accepted: []) == nil)
    }

    // MARK: The system's encoder

    /// The one question that is put to the system: it answers for a rate AAC has. Asking makes a converter in memory
    /// and writes nothing.
    @Test func theSystemsEncoderListsBitRatesForARateAACHas() throws {
        let listed = try #require(AACEncoding.acceptedBitRates(sampleRate: 44_100, channels: 2))

        #expect(!listed.isEmpty)
        #expect(listed.contains(192_000))
    }

    @Test(arguments: [0, -1, 3, 8])
    func theSystemsEncoderIsNotAskedForChannelCountsItCannotDescribe(channels: Int) {
        #expect(AACEncoding.acceptedBitRates(sampleRate: 44_100, channels: channels) == nil)
    }
}
