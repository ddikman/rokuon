import Foundation

/// The formats a file can be converted to, in the order the Convert To menu lists them.
public nonisolated enum ConversionFormat: String, CaseIterable, Identifiable, Sendable {
    case wav
    case aiff
    case m4aAAC
    case appleLossless
    case flac

    public var id: String { rawValue }

    /// The name the menu shows: `WAV`, `AIFF`, `M4A (AAC)`, `Apple Lossless` or `FLAC`.
    public var displayName: String {
        switch self {
        case .wav: "WAV"
        case .aiff: "AIFF"
        case .m4aAAC: "M4A (AAC)"
        case .appleLossless: "Apple Lossless"
        case .flac: "FLAC"
        }
    }

    /// The extension of the file that is written. AAC and Apple Lossless are both `m4a`.
    public var fileExtension: String {
        switch self {
        case .wav: "wav"
        case .aiff: "aiff"
        case .m4aAAC, .appleLossless: "m4a"
        case .flac: "flac"
        }
    }
}
