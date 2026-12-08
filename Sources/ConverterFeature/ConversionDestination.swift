import Foundation
import RokuonCore
import os

private nonisolated let logger = Logger.rokuon("ConverterFeature")

/// Where a converted file goes: next to its source, or in a fallback folder when the source's folder cannot be written
/// to. The name is always one that nothing has taken yet, so no file of the user's is ever the destination.
public nonisolated enum ConversionDestination {
    public nonisolated struct Resolved: Equatable, Sendable {
        public let url: URL
        /// Whether the file goes to the fallback folder because the source's folder is read-only.
        public let usedFallback: Bool
    }

    /// The source's base name with the format's extension, in the source's folder; ` 2`, ` 3`, ... is added before the
    /// extension when that name is taken, which includes the source itself when it already has that extension.
    ///
    /// A folder that cannot be written to sends the file to `fallbackDirectory()` instead, which is only called then.
    /// If the fallback cannot be had either, the file is reported as one that cannot be written
    /// (`ConversionError.writeFailed`, with the name it would have had).
    ///
    /// Only a name is chosen. The file is not created, so the engine still has to claim the name when it writes.
    public static func resolve(
        source: URL,
        format: ConversionFormat,
        fallbackDirectory: () throws -> URL,
        fileManager: FileManager = .default,
    ) throws -> Resolved {
        let fileName = source.deletingPathExtension().lastPathComponent + "." + format.fileExtension
        let sourceFolder = source.deletingLastPathComponent()

        if fileManager.isWritableFile(atPath: sourceFolder.path) {
            let url = FileNaming.uniqueURL(
                for: sourceFolder.appendingPathComponent(fileName),
                fileManager: fileManager,
            )
            return Resolved(url: url, usedFallback: false)
        }

        let fallbackFolder: URL
        do {
            fallbackFolder = try fallbackDirectory()
        } catch {
            logger.error("No folder for \(fileName): \(String(describing: error), privacy: .public)")
            throw ConversionError.writeFailed(fileName)
        }
        let url = FileNaming.uniqueURL(for: fallbackFolder.appendingPathComponent(fileName), fileManager: fileManager)
        return Resolved(url: url, usedFallback: true)
    }
}
