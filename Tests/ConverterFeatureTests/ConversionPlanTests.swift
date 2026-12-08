import ConverterFeature
import Foundation
import RokuonCore
import Testing

struct ConversionPlanTests {
    /// A source as the kernel would describe it. The duration plays no part in the rules.
    private static func source(
        sampleRate: Double,
        channelCount: Int,
        formatName: String,
        bitDepth: Int?,
    ) -> AudioFileInfo {
        AudioFileInfo(
            duration: 1,
            sampleRate: sampleRate,
            channelCount: channelCount,
            formatName: formatName,
            bitDepth: bitDepth,
        )
    }

    private static let wav16Stereo = source(sampleRate: 44_100, channelCount: 2, formatName: "WAV", bitDepth: 16)
    private static let wav24HighRes = source(sampleRate: 96_000, channelCount: 2, formatName: "WAV", bitDepth: 24)
    private static let mp3Mono = source(sampleRate: 44_100, channelCount: 1, formatName: "MP3", bitDepth: nil)

    @Test func sixteenBitStereoWAVStaysSixteenBitWAV() {
        let plan = ConversionPlan.make(for: .wav, source: Self.wav16Stereo)

        #expect(plan.sampleRate == 44_100)
        #expect(plan.channelCount == 2)
        #expect(plan.bitDepth == 16)
        #expect(plan.bitRate == nil)
    }

    @Test func highResolutionLosslessKeepsItsRateAndDepthInFLAC() {
        let plan = ConversionPlan.make(for: .flac, source: Self.wav24HighRes)

        #expect(plan.sampleRate == 96_000)
        #expect(plan.channelCount == 2)
        #expect(plan.bitDepth == 24)
        #expect(plan.bitRate == nil)
    }

    /// AAC caps the sample rate at 48 kHz, has no bit depth and gets 256 kbps for stereo.
    @Test func highResolutionStereoBecomesStereoAACAt48kHz() {
        let plan = ConversionPlan.make(for: .m4aAAC, source: Self.wav24HighRes)

        #expect(plan.sampleRate == 48_000)
        #expect(plan.channelCount == 2)
        #expect(plan.bitDepth == nil)
        #expect(plan.bitRate == 256_000)
    }

    @Test func lossySourceBecomesSixteenBitAIFF() {
        let plan = ConversionPlan.make(for: .aiff, source: Self.mp3Mono)

        #expect(plan.sampleRate == 44_100)
        #expect(plan.channelCount == 1)
        #expect(plan.bitDepth == 16)
        #expect(plan.bitRate == nil)
    }

    @Test func monoGetsHalfTheAACBitRate() {
        let plan = ConversionPlan.make(for: .m4aAAC, source: Self.mp3Mono)

        #expect(plan.sampleRate == 44_100)
        #expect(plan.channelCount == 1)
        #expect(plan.bitDepth == nil)
        #expect(plan.bitRate == 128_000)
    }

    /// Anything over 16 bits is kept as 24, whatever the source's own depth is.
    @Test(
        arguments: [
            (8, 16),
            (16, 16),
            (17, 24),
            (20, 24),
            (24, 24),
            (32, 24),
        ]
    )
    func depthIsSixteenOrTwentyFour(sourceDepth: Int, expected: Int) {
        let source = Self.source(sampleRate: 48_000, channelCount: 2, formatName: "WAV", bitDepth: sourceDepth)

        for format in [ConversionFormat.wav, .aiff, .appleLossless, .flac] {
            #expect(ConversionPlan.make(for: format, source: source).bitDepth == expected, "\(format)")
        }
    }

    @Test func appleLosslessTwentyBitBecomesTwentyFour() {
        let source = Self.source(sampleRate: 44_100, channelCount: 2, formatName: "Apple Lossless", bitDepth: 20)

        #expect(ConversionPlan.make(for: .appleLossless, source: source).bitDepth == 24)
    }

    @Test func thirtyTwoBitWAVBecomesTwentyFourBit() {
        let source = Self.source(sampleRate: 44_100, channelCount: 2, formatName: "WAV", bitDepth: 32)

        #expect(ConversionPlan.make(for: .wav, source: source).bitDepth == 24)
    }

    @Test func eightBitWAVBecomesSixteenBit() {
        let source = Self.source(sampleRate: 44_100, channelCount: 1, formatName: "WAV", bitDepth: 8)

        #expect(ConversionPlan.make(for: .wav, source: source).bitDepth == 16)
    }

    /// A lossy source has no bit depth, so every format that has one gets sixteen bits, however it was encoded.
    @Test(arguments: [ConversionFormat.wav, .aiff, .appleLossless, .flac])
    func lossySourceGetsSixteenBits(format: ConversionFormat) {
        #expect(ConversionPlan.make(for: format, source: Self.mp3Mono).bitDepth == 16)
    }

    /// A rate AAC can use is kept: the plan only caps, it does not raise.
    @Test func lowAACSampleRateIsKept() {
        let source = Self.source(sampleRate: 8_000, channelCount: 1, formatName: "AAC", bitDepth: nil)

        let plan = ConversionPlan.make(for: .m4aAAC, source: source)

        #expect(plan.sampleRate == 8_000)
        #expect(plan.channelCount == 1)
    }

    /// Only AAC caps the rate. The other formats keep what the source has, however high.
    @Test(arguments: [ConversionFormat.wav, .aiff, .appleLossless, .flac])
    func otherFormatsKeepTheSourceSampleRate(format: ConversionFormat) {
        let plan = ConversionPlan.make(for: format, source: Self.wav24HighRes)

        #expect(plan.sampleRate == 96_000)
    }

    @Test func channelCountIsAlwaysKept() {
        let surround = Self.source(sampleRate: 48_000, channelCount: 6, formatName: "WAV", bitDepth: 24)

        for format in ConversionFormat.allCases {
            #expect(ConversionPlan.make(for: format, source: surround).channelCount == 6, "\(format)")
        }
    }
}

struct ConversionFormatTests {
    @Test(
        arguments: [
            (ConversionFormat.wav, "WAV", "wav"),
            (ConversionFormat.aiff, "AIFF", "aiff"),
            (ConversionFormat.m4aAAC, "M4A (AAC)", "m4a"),
            (ConversionFormat.appleLossless, "Apple Lossless", "m4a"),
            (ConversionFormat.flac, "FLAC", "flac"),
        ]
    )
    func namesAndExtensions(format: ConversionFormat, displayName: String, fileExtension: String) {
        #expect(format.displayName == displayName)
        #expect(format.fileExtension == fileExtension)
    }

    /// The menu lists the formats in this order.
    @Test func allCasesAreInMenuOrder() {
        #expect(ConversionFormat.allCases == [.wav, .aiff, .m4aAAC, .appleLossless, .flac])
    }

    @Test func idsAreUnique() {
        let ids = ConversionFormat.allCases.map(\.id)

        #expect(Set(ids).count == ids.count)
    }
}
