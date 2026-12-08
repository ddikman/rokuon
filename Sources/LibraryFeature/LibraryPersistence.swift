import Foundation
import RokuonCore
import Synchronization
import os

private nonisolated let logger = Logger.rokuon("LibraryFeature")

/// Where the list is kept between launches: the seam between `LibraryStore` and the file system.
public protocol LibraryPersistence: Sendable {
    /// The saved tracks, or `[]` when nothing has been saved yet. They come back with `isMissing` unset: whether a
    /// file is still there is for the store to find out.
    nonisolated func load() throws -> [Track]
    nonisolated func save(_ tracks: [Track]) throws
}

/// The list as a JSON file: `{"version": 1, "tracks": [...]}`, written atomically.
public nonisolated struct FileLibraryPersistence: LibraryPersistence {
    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `~/Library/Application Support/Rokuon/library.json`, with its folder made on the way.
    public static func standard() throws -> FileLibraryPersistence {
        let folder = try RokuonDirectories.applicationSupport()
        return FileLibraryPersistence(fileURL: folder.appendingPathComponent("library.json"))
    }

    /// A file that cannot be read, or is not a list this version understands, is never an error and never thrown
    /// away: it is renamed to `library.corrupt.json` beside it and the list starts empty.
    public func load() throws -> [Track] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        do {
            let document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: fileURL))
            guard document.version == Document.currentVersion else {
                throw UnsupportedVersion(version: document.version)
            }
            return document.tracks
        } catch {
            logger.error("Couldn't read the list, setting it aside: \(String(describing: error), privacy: .public)")
            try setAside()
            return []
        }
    }

    /// Writes to a temporary file in the same folder and renames it over the list, so a crash halfway leaves the old
    /// list whole. The folder is made first if it is not there yet.
    public func save(_ tracks: [Track]) throws {
        _ = try RokuonDirectories.ensureDirectory(fileURL.deletingLastPathComponent())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(Document(version: Document.currentVersion, tracks: tracks))
        try data.write(to: fileURL, options: .atomic)
    }

    /// Both files are the app's own, so an older `library.corrupt.json` gives way to the newer one.
    private func setAside() throws {
        let name = fileURL.deletingPathExtension().lastPathComponent
        let fileExtension = fileURL.pathExtension
        let corruptName = fileExtension.isEmpty ? "\(name).corrupt" : "\(name).corrupt.\(fileExtension)"
        let corruptURL = fileURL.deletingLastPathComponent().appendingPathComponent(corruptName)
        if FileManager.default.fileExists(atPath: corruptURL.path) {
            try FileManager.default.removeItem(at: corruptURL)
        }
        try FileManager.default.moveItem(at: fileURL, to: corruptURL)
    }

    private struct Document: Codable {
        static let currentVersion = 1
        var version: Int
        var tracks: [Track]
    }

    private struct UnsupportedVersion: Error {
        var version: Int
    }
}

/// A list that lives in memory, for tests and previews. It acts like a file that starts out holding `tracks`.
public nonisolated final class InMemoryLibraryPersistence: LibraryPersistence {
    private struct State {
        var tracks: [Track]
        var saveCount = 0
    }

    private let state: Mutex<State>

    public init(tracks: [Track] = []) {
        state = Mutex(State(tracks: tracks))
    }

    /// What a load would return now: the tracks it was made with until the first save, then those of the latest save.
    public var saved: [Track] {
        state.withLock { $0.tracks }
    }

    /// How many times `save` has been called.
    public var saveCount: Int {
        state.withLock { $0.saveCount }
    }

    public func load() throws -> [Track] {
        saved
    }

    public func save(_ tracks: [Track]) throws {
        state.withLock {
            $0.tracks = tracks
            $0.saveCount += 1
        }
    }
}
