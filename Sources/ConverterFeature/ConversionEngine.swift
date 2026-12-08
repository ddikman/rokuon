import Foundation

/// Why one file could not be converted. The message is what the person sees beside the file's name.
public nonisolated enum ConversionError: LocalizedError, Equatable, Sendable {
    /// The source could not be opened or read. The name is the source's file name, without its folder.
    case unreadableSource(String)
    /// The source has more channels than the format can hold. The name is the source's file name.
    case unsupportedLayout(String)
    /// The output could not be created or written, or its name was already taken. The name is the output's file name.
    case writeFailed(String)
    /// The conversion did not give a file that works: the new file cannot be opened again, or holds no audio although
    /// the source did, or the converter failed on the way. The name is the source's file name.
    case conversionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unreadableSource(let name): "Couldn't open \(name)."
        case .unsupportedLayout(let name): "\(name) has more channels than this format supports."
        case .writeFailed(let name): "Couldn't write \(name). Check that the disk has space."
        case .conversionFailed(let name): "Couldn't convert \(name)."
        }
    }
}

/// The seam over the file conversion: one file in, one new file out.
///
/// What every engine promises:
/// - Nothing is overwritten. If a file is already at `destination`, the call throws `ConversionError.writeFailed` and
///   leaves that file as it was.
/// - When the call throws, whatever it wrote at `destination` is removed again, and only that.
/// - When the call succeeds, the file at `destination` opens again. An output that does not, or that holds no audio
///   although the source did, is a failure: `ConversionError.conversionFailed`.
/// - `progress` gets values from 0 to 1 that never decrease, and the last one is exactly 1 when the call succeeds. It may
///   be called on any thread, so it must be cheap and thread-safe.
/// - A cancelled task makes the call throw `CancellationError`.
public protocol ConversionEngine: Sendable {
    nonisolated func convert(
        _ source: URL,
        to format: ConversionFormat,
        destination: URL,
        progress: @escaping @Sendable (Double) -> Void,
    ) async throws
}
