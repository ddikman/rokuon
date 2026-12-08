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
    /// away: it is renamed to `library.corrupt.json` beside it and the list starts empty. When that name is taken by an
    /// earlier one it gets the next free name, `library.corrupt 2.json`, `library.corrupt 3.json` and so on, so no copy
    /// that was set aside is ever replaced.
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

    /// Renames the bad list beside itself and removes nothing. A copy set aside earlier can be the only copy of a good
    /// list, such as one a newer build wrote, so a taken name is never freed: the bad list takes the next free one.
    /// `moveItem` refuses to replace a file, so even a name that is taken between the choice and the rename is kept.
    private func setAside() throws {
        let name = fileURL.deletingPathExtension().lastPathComponent
        let fileExtension = fileURL.pathExtension
        let corruptName = fileExtension.isEmpty ? "\(name).corrupt" : "\(name).corrupt.\(fileExtension)"
        let folder = fileURL.deletingLastPathComponent()
        let corruptURL = FileNaming.uniqueURL(for: folder.appendingPathComponent(corruptName))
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
