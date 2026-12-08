import RokuonCore

/// What a converted file keeps of its source: the quality rules of spec section 3.4 as plain data, so they are
/// tested without touching audio.
public nonisolated struct ConversionPlan: Equatable, Sendable {
    public let sampleRate: Double
    public let channelCount: Int
    /// 16 or 24 for WAV, AIFF, Apple Lossless and FLAC; `nil` for AAC, which is lossy and has no depth.
    public let bitDepth: Int?
    /// For AAC, 256 kbps stereo and 128 kbps mono; `nil` for every other format.
    public let bitRate: Int?

    /// Sample rate and channel count are the source's. AAC is capped at 48 kHz. The lossless formats are 24-bit when the
    /// source is lossless with more than 16 bits, and 16-bit otherwise, so a lossy source also gets 16 bits.
    public static func make(for format: ConversionFormat, source: AudioFileInfo) -> ConversionPlan {
        switch format {
        case .m4aAAC:
            ConversionPlan(
                sampleRate: min(source.sampleRate, aacMaximumSampleRate),
                channelCount: source.channelCount,
                bitDepth: nil,
                bitRate: source.channelCount == 1 ? monoBitRate : stereoBitRate,
            )
        case .wav, .aiff, .appleLossless, .flac:
            ConversionPlan(
                sampleRate: source.sampleRate,
                channelCount: source.channelCount,
                bitDepth: bitDepth(of: source),
                bitRate: nil,
            )
        }
    }

    private static let aacMaximumSampleRate = 48_000.0
    /// Stereo, and anything wider: the engine only writes mono and stereo AAC, so the rate is never used for more.
    private static let stereoBitRate = 256_000
    private static let monoBitRate = 128_000
    private static let standardDepth = 16
    private static let deepDepth = 24

    private static func bitDepth(of source: AudioFileInfo) -> Int {
        guard let sourceDepth = source.bitDepth, sourceDepth > standardDepth else {
            return standardDepth
        }
        return deepDepth
    }
}
