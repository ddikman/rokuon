import Foundation

/// The folders the app writes to, created on first use.
public enum RokuonDirectories {
    /// `~/Music/Rokuon`: where recordings go.
    public static func recordings(fileManager: FileManager = .default) throws -> URL {
        let music = try fileManager.url(for: .musicDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        return try ensureDirectory(
            music.appendingPathComponent("Rokuon", isDirectory: true),
            fileManager: fileManager,
        )
    }

    /// `~/Music/Rokuon/Converted`: where a converted file goes when its source's folder cannot be written to.
    public static func converted(fileManager: FileManager = .default) throws -> URL {
        let recordingsFolder = try recordings(fileManager: fileManager)
        return try ensureDirectory(
            recordingsFolder.appendingPathComponent("Converted", isDirectory: true),
            fileManager: fileManager,
        )
    }

    /// `~/Library/Application Support/Rokuon`: where the app keeps its own files, such as the list.
    public static func applicationSupport(fileManager: FileManager = .default) throws -> URL {
        let support = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false,
        )
        return try ensureDirectory(
            support.appendingPathComponent("Rokuon", isDirectory: true),
            fileManager: fileManager,
        )
    }

    /// Creates the folder and any missing folders above it, and returns it. A folder that is already there is left
    /// as it is; a file in the way is an error, and stays untouched.
    public static func ensureDirectory(_ url: URL, fileManager: FileManager = .default) throws -> URL {
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
