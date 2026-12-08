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
    /// Every row the batch stands for, the new ones and the ones already listed together, in the order the files were
    /// named, a folder at the place where it was named. The first of them is the first file opened. A file that could
    /// not be opened is not here.
    public var touched: [Track] = []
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
    /// The read of the saved list while it is under way, so that every caller that needs it waits for the same one.
    @ObservationIgnored private var reading: Task<[Track], Never>?
    /// Whether the saved rows are in `tracks`. Until they are, `tracks` is not the saved list and is never written.
    @ObservationIgnored private var hasRead = false

    /// `saveDelay` is how long the list waits after a change before it is written, so a burst of changes is one write.
    public init(persistence: any LibraryPersistence, saveDelay: Duration = .milliseconds(500)) {
        self.persistence = persistence
        self.saveDelay = saveDelay
        tracks = []
        selection = []
    }

    /// A store that already holds `tracks`, for previews. It counts as read: reading would look for their files, which
    /// do not exist, and swap the rows for what it found.
    convenience init(persistence: any LibraryPersistence, tracks: [Track]) {
        self.init(persistence: persistence)
        self.tracks = tracks
        hasRead = true
    }

    // MARK: Loading and saving

    /// Makes sure the saved list has been read, and waits until it has. The read finds out which of the files are
    /// still there, following a moved file through its bookmark.
    ///
    /// The saved list is read once. The first call starts the read; a call that comes while it is under way waits for
    /// that same read, and one that comes after it returns at once, so `tracks` is never replaced by the saved list a
    /// second time. `add` makes sure of the read itself, so a file opened before the launch has finished joins the
    /// saved rows. Call it at launch anyway, to have the rows without waiting for the first `add`.
    public func load() async {
        await readSavedList()
    }

    /// Writes the list now and drops the save that was waiting. For quitting, when there is no time to wait.
    ///
    /// It does nothing until the saved list has been read: before that the list in memory is not the saved one, and
    /// writing it would replace the saved list with a shorter one, or with none.
    public func flush() {
        pendingSave?.cancel()
        pendingSave = nil
        guard hasRead else { return }
        do {
            try persistence.save(tracks)
        } catch {
            logger.error("Couldn't save the list: \(error.logSummary, privacy: .public)")
        }
    }

    /// The saved rows are put into `tracks` once, by whichever caller is resumed first, before any other change to the
    /// list: `add` waits for this, and nothing else adds rows.
    private func readSavedList() async {
        guard !hasRead else { return }
        let read: Task<[Track], Never>
        if let reading {
            read = reading
        } else {
            let persistence = persistence
            read = Task { await LibraryFiles.load(from: persistence) }
            reading = read
        }
        let saved = await read.value
        // Every caller that waited comes back here, and only the first of them has anything left to do.
        guard !hasRead else { return }
        hasRead = true
        reading = nil
        tracks = saved
        selection.formIntersection(saved.map(\.id))
    }

    /// Writing is one file of about 1.8 KB for every track, nearly all of it the track's bookmark: a thousand tracks are
    /// 1.8 MB and take about 5 ms. That is short enough for the main actor, and staying there keeps a late save and
    /// `flush()` in order, which a write on another thread could not promise.
    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self, saveDelay] in
            do {
                try await Task.sleep(for: saveDelay)
                // A newer change cancels this save. When that comes just as the wait is over, the sleep returns all the
                // same, and writing now would cut the newer save's wait short.
                try Task.checkCancellation()
            } catch {
                return
            }
            self?.flush()
        }
    }

    // MARK: Changing the list

    /// Adds the audio files among `urls`, looking inside folders, and selects the rows they belong to.
    ///
    /// It first waits for the saved list to be read (see `load()`), so the new rows come after the saved ones and the
    /// result names rows that are in the list, whether or not `load()` was called, or has finished.
    ///
    /// A file already in the list, itself or through a symbolic link, gets no second row: its existing row is selected
    /// instead. Files macOS cannot open are left out and counted in `statusMessage`.
    @discardableResult
    public func add(_ urls: [URL]) async -> AddResult {
        await readSavedList()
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

    /// Checks the files again: a file that was deleted or moved away is dimmed, and one that has come back is not. One
    /// look at the disk per row, so it is cheap for a list of this size. `AppModel` calls it when a file has failed to
    /// play, so that a row whose file is gone is dimmed.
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
                    result.touched.append(existing)
                } else {
                    tracks.append(track)
                    rows[track.url.path] = track
                    result.added.append(track)
                    result.touched.append(track)
                }
            case .alreadyListed(let path):
                // A row removed in the meantime leaves nothing to select.
                if let existing = rows[path] {
                    result.alreadyPresent.append(existing)
                    result.touched.append(existing)
                }
            case .unreadable(let url):
                result.failed.append(url)
            }
        }

        let touchedIDs = Set(result.touched.map(\.id))
        if !touchedIDs.isEmpty {
            selection = touchedIDs
            scrollTarget = tracks.last { touchedIDs.contains($0.id) }?.id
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
