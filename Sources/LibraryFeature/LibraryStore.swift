import Foundation
import Observation
import RokuonCore
import SwiftUI
import os

private nonisolated let logger = Logger.rokuon("LibraryFeature")

/// What `LibraryStore.add` did with the files it was given, so the caller can tell the user.
public nonisolated struct AddResult: Equatable, Sendable {
    /// The rows made for files new to the list, in the order they were appended.
    public var added: [Track]
    /// The rows that already stood for a file named in the batch, so no second row was made.
    public var alreadyPresent: [Track]
    /// The files that could not be opened, as the caller named them.
    public var failed: [URL]
}

/// The list: its tracks, which are selected, and what to say about the last thing that went wrong. It saves itself
/// shortly after every change.
@Observable
public final class LibraryStore {
    public private(set) var tracks: [Track]
    public var selection: Set<Track.ID>
    /// A sentence for the user about the last `add`, such as `1 file couldn't be opened`; `nil` once dismissed.
    public private(set) var statusMessage: String?
    /// A row the list should scroll into view. The list clears it once it has.
    public var scrollTarget: Track.ID?

    @ObservationIgnored private let persistence: any LibraryPersistence
    @ObservationIgnored private let saveDelay: Duration
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    /// `saveDelay` is how long the list waits after a change before it is written, so a burst of changes is one write.
    public init(persistence: any LibraryPersistence, saveDelay: Duration = .milliseconds(500)) {
        self.persistence = persistence
        self.saveDelay = saveDelay
        tracks = []
        selection = []
    }

    /// A store that already holds `tracks`, for previews. Loading would look for their files.
    convenience init(persistence: any LibraryPersistence, tracks: [Track]) {
        self.init(persistence: persistence)
        self.tracks = tracks
    }

    // MARK: Loading and saving

    /// Reads the saved list and finds out which of its files are still there, following a moved file through its
    /// bookmark. Call it once, at launch, before anything is added.
    public func load() async {
        tracks = await LibraryFiles.load(from: persistence)
        selection.formIntersection(tracks.map(\.id))
    }

    /// Writes the list now and drops the save that was waiting. For quitting, when there is no time to wait.
    public func flush() {
        pendingSave?.cancel()
        pendingSave = nil
        do {
            try persistence.save(tracks)
        } catch {
            logger.error("Couldn't save the list: \(String(describing: error), privacy: .public)")
        }
    }

    /// Writing is a few kilobytes to one file, so it stays on the main actor: that keeps a late save and `flush()` in
    /// order, which a write on another thread could not promise.
    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self, saveDelay] in
            do {
                try await Task.sleep(for: saveDelay)
            } catch {
                return
            }
            self?.flush()
        }
    }

    // MARK: Changing the list

    /// Adds the audio files among `urls`, looking inside folders, and selects the rows they belong to.
    ///
    /// A file already in the list, itself or through a symbolic link, gets no second row: its existing row is selected
    /// instead. Files macOS cannot open are left out and counted in `statusMessage`.
    @discardableResult
    public func add(_ urls: [URL]) async -> AddResult {
        let listed = Set(tracks.map { $0.url.path })
        let candidates = await LibraryFiles.prepare(urls, listed: listed)
        return apply(candidates)
    }

    /// Takes the rows off the list. The files are not touched.
    public func remove(_ ids: Set<Track.ID>) {
        guard tracks.contains(where: { ids.contains($0.id) }) else { return }
        tracks.removeAll { ids.contains($0.id) }
        selection.subtract(ids)
        if let scrollTarget, ids.contains(scrollTarget) {
            self.scrollTarget = nil
        }
        scheduleSave()
    }

    public func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        guard !source.isEmpty else { return }
        tracks.move(fromOffsets: source, toOffset: destination)
        scheduleSave()
    }

    public func dismissStatus() {
        statusMessage = nil
    }

    /// Checks the files again, for when the app comes back to the front: a file that was deleted or moved away is
    /// dimmed, and one that has come back is not. One look at the disk per row, so it is cheap for a list of this size.
    public func refreshAvailability() {
        for index in tracks.indices {
            let isMissing = !LibraryFiles.isFile(at: tracks[index].url)
            if tracks[index].isMissing != isMissing {
                tracks[index].isMissing = isMissing
            }
        }
    }

    /// Appends what `prepare` found. This is where a file is checked against the list once more, because another
    /// `add` or a `remove` can have finished while this one was probing.
    private func apply(_ candidates: [Candidate]) -> AddResult {
        var result = AddResult(added: [], alreadyPresent: [], failed: [])
        var rows = Dictionary(tracks.map { ($0.url.path, $0) }, uniquingKeysWith: { first, _ in first })

        for candidate in candidates {
            switch candidate {
            case .new(let track):
                if let existing = rows[track.url.path] {
                    result.alreadyPresent.append(existing)
                } else {
                    tracks.append(track)
                    rows[track.url.path] = track
                    result.added.append(track)
                }
            case .alreadyListed(let path):
                // A row removed in the meantime leaves nothing to select.
                if let existing = rows[path] {
                    result.alreadyPresent.append(existing)
                }
            case .unreadable(let url):
                result.failed.append(url)
            }
        }

        let touched = Set((result.added + result.alreadyPresent).map(\.id))
        if !touched.isEmpty {
            selection = touched
            scrollTarget = tracks.last { touched.contains($0.id) }?.id
        }
        if !result.failed.isEmpty {
            let count = result.failed.count
            statusMessage = "\(count) \(count == 1 ? "file" : "files") couldn't be opened"
        }
        if !result.added.isEmpty {
            scheduleSave()
        }
        return result
    }

    // MARK: Reading the list

    public func track(_ id: Track.ID) -> Track? {
        tracks.first { $0.id == id }
    }

    /// The next row after `id` whose file is there, or `nil` when `id` is not listed or nothing playable follows it.
    public func playableTrack(after id: Track.ID) -> Track? {
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return nil }
        return tracks[(index + 1)...].first { !$0.isMissing }
    }

    /// The nearest row before `id` whose file is there, or `nil` when `id` is not listed or nothing playable precedes it.
    public func playableTrack(before id: Track.ID) -> Track? {
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return nil }
        return tracks[..<index].last { !$0.isMissing }
    }

    public var firstPlayableTrack: Track? {
        tracks.first { !$0.isMissing }
    }

    /// The selected rows, in the order of the list and not of the selection.
    public var selectedTracks: [Track] {
        tracks.filter { selection.contains($0.id) }
    }

    /// The length of every track whose length is known, in seconds.
    public var totalDuration: TimeInterval {
        tracks.reduce(0) { $0 + ($1.duration ?? 0) }
    }

    /// The footer line: `4 tracks · 50 sec`, `1 track · 3 min`, `No tracks`. Every track counts, a missing one too.
    public var summary: String {
        guard !tracks.isEmpty else { return "No tracks" }
        return "\(tracks.count) \(tracks.count == 1 ? "track" : "tracks") · \(TimeFormat.summary(totalDuration))"
    }
}

// MARK: - Work off the main actor

/// What a batch of files turned out to be.
private nonisolated enum Candidate: Sendable {
    /// A file new to the list, with its length and bookmark.
    case new(Track)
    /// A file the list already held when the batch began, named by its resolved path.
    case alreadyListed(path: String)
    /// A file macOS could not open, as the caller named it.
    case unreadable(URL)
}

/// Everything the store does that reads the disk. Opening an audio file, making a bookmark and walking a folder block
/// for as long as the disk takes, which for a network volume is long, so none of it runs on the main actor.
private nonisolated enum LibraryFiles {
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
