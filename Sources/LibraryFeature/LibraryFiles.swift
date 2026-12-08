import Foundation
import RokuonCore
import os

private nonisolated let logger = Logger.rokuon("LibraryFeature")

/// What a batch of files turned out to be.
nonisolated enum Candidate: Sendable {
    /// A file new to the list, with its length and bookmark.
    case new(Track)
    /// A file the list already held when the batch began, named by its resolved path.
    case alreadyListed(path: String)
    /// A file macOS could not open, as the caller named it.
    case unreadable(URL)
}

/// Everything the store does that reads the disk. Opening an audio file, making a bookmark and walking a folder block
/// for as long as the disk takes, which for a network volume is long, so none of it runs on the main actor.
nonisolated enum LibraryFiles {
    /// Finds the audio files among `urls` and opens each one that the list does not hold yet. `listed` is the resolved
    /// path of every row in the list. A file named twice, by two names for it or by a folder and by itself, comes
    /// back once.
    @concurrent
    static func prepare(_ urls: [URL], listed: Set<String>) async -> [Candidate] {
        var candidates: [Candidate] = []
        var seen: Set<String> = []
        for url in SupportedAudio.expand(urls) {
            if Task.isCancelled { break }
            let resolved = url.resolvingSymlinksInPath()
            guard seen.insert(resolved.path).inserted else { continue }

            if listed.contains(resolved.path) {
                candidates.append(.alreadyListed(path: resolved.path))
            } else if let track = makeTrack(for: resolved) {
                candidates.append(.new(track))
            } else {
                candidates.append(.unreadable(url))
            }
        }
        return candidates
    }

    /// The saved list, each file looked for where it was and then, if it is gone from there, where its bookmark says
    /// it went.
    @concurrent
    static func load(from persistence: any LibraryPersistence) async -> [Track] {
        do {
            return try persistence.load().map(locate)
        } catch {
            logger.error("Couldn't load the list: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    /// Whether there is a file at `url`. A folder in its place does not count.
    static func isFile(at url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && !isDirectory.boolValue
    }

    private static func makeTrack(for url: URL) -> Track? {
        do {
            let info = try AudioFileInfo.load(from: url)
            return Track(url: url, bookmark: bookmark(for: url), duration: info.duration)
        } catch {
            // `AudioFileInfo.load` has logged why.
            return nil
        }
    }

    private static func bookmark(for url: URL) -> Data? {
        do {
            return try url.bookmarkData()
        } catch {
            logger.error("Couldn't bookmark \(url.lastPathComponent): \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// `saved` with its URL made current and `isMissing` worked out.
    private static func locate(_ saved: Track) -> Track {
        var track = saved
        if isFile(at: track.url) {
            track.url = track.url.resolvingSymlinksInPath()
            track.isMissing = false
        } else if let moved = follow(track.bookmark) {
            track.url = moved.url
            track.bookmark = moved.bookmark ?? track.bookmark
            track.isMissing = false
        } else {
            track.isMissing = true
        }
        return track
    }

    /// Where `bookmark` says its file is now, with a fresh bookmark when the old one has gone stale. `nil` when the
    /// file cannot be found, or when it was put in the Trash: Finder keeps a file's identity when it moves it there,
    /// so the bookmark still finds it, but to the person who threw it away it is gone.
    private static func follow(_ bookmark: Data?) -> (url: URL, bookmark: Data?)? {
        guard let bookmark else { return nil }
        var isStale = false
        // A bookmark that does not resolve means the file is gone. That is not an error worth a message.
        guard
            let found = try? URL(
                resolvingBookmarkData: bookmark,
                options: [.withoutUI, .withoutMounting],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale,
            )
        else { return nil }

        let url = found.resolvingSymlinksInPath()
        guard isFile(at: url), Set(url.pathComponents).isDisjoint(with: [".Trash", ".Trashes"]) else { return nil }
        return (url, isStale ? self.bookmark(for: url) : nil)
    }
}
