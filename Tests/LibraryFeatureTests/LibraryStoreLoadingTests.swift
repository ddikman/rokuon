import Foundation
import LibraryFeature
import RokuonTestSupport
import Testing

struct LibraryStoreLoadingTests {
    @Test func loadMarksMissingFiles() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let present = try ToneFile.make(named: "present", in: directory.url)
        let gone = directory.url.appendingPathComponent("gone.wav")
        let persistence = InMemoryLibraryPersistence(tracks: [Track(url: present), Track(url: gone)])
        let store = LibraryStore(persistence: persistence)

        await store.load()

        #expect(store.tracks.map(\.displayName) == ["present.wav", "gone.wav"])
        #expect(store.tracks.map(\.isMissing) == [false, true])
    }

    @Test func loadFollowsMovedFileThroughBookmark() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "before", in: directory.url)
        let persistence = InMemoryLibraryPersistence()
        let first = LibraryStore(persistence: persistence)
        await first.add([file])
        first.flush()
        let moved = directory.url.appendingPathComponent("after.wav")
        try FileManager.default.moveItem(at: file, to: moved)

        let second = LibraryStore(persistence: persistence)
        await second.load()

        let track = try #require(second.tracks.first)
        #expect(second.tracks.count == 1)
        #expect(track.url == moved.resolvingSymlinksInPath())
        #expect(track.displayName == "after.wav")
        #expect(!track.isMissing)
    }

    /// Finder keeps a file's identity when it moves it to the Trash, so a bookmark finds it there. It is gone to the
    /// person who put it there.
    @Test func loadTreatsAFileInTheTrashAsMissing() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "song", in: directory.url)
        let persistence = InMemoryLibraryPersistence()
        let first = LibraryStore(persistence: persistence)
        await first.add([file])
        first.flush()
        let trash = directory.url.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: false)
        try FileManager.default.moveItem(at: file, to: trash.appendingPathComponent("song.wav"))

        let second = LibraryStore(persistence: persistence)
        await second.load()

        #expect(second.tracks.map(\.isMissing) == [true])
    }

    /// A list saved with a link in a path, say before the user turned a folder into a link, still holds the same file
    /// as the path without it. Adding that file must find the row, not make a second one.
    @Test func loadedTrackWithALinkInItsPathIsRecognisedByAdd() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let folder = directory.url.appendingPathComponent("real", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let file = try ToneFile.make(named: "a", in: folder)
        let link = directory.url.appendingPathComponent("link", isDirectory: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder)
        let persistence = InMemoryLibraryPersistence(tracks: [Track(url: link.appendingPathComponent("a.wav"))])
        let store = LibraryStore(persistence: persistence)

        await store.load()
        let result = await store.add([file])

        #expect(store.tracks.count == 1)
        #expect(result.added.isEmpty)
        #expect(result.alreadyPresent.count == 1)
    }

    @Test func playableTrackAfterAndBeforeSkipMissing() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let first = try ToneFile.make(named: "a", in: directory.url)
        let gone = directory.url.appendingPathComponent("b.wav")
        let last = try ToneFile.make(named: "c", in: directory.url)
        let persistence = InMemoryLibraryPersistence(tracks: [Track(url: first), Track(url: gone), Track(url: last)])
        let store = LibraryStore(persistence: persistence)
        await store.load()
        let ids = store.tracks.map(\.id)

        #expect(store.tracks.map(\.isMissing) == [false, true, false])
        #expect(store.playableTrack(after: ids[0])?.id == ids[2])
        #expect(store.playableTrack(before: ids[2])?.id == ids[0])
        #expect(store.playableTrack(after: ids[2]) == nil)
        #expect(store.playableTrack(before: ids[0]) == nil)
        #expect(store.playableTrack(after: UUID()) == nil)
        #expect(store.playableTrack(before: UUID()) == nil)
        #expect(store.firstPlayableTrack?.id == ids[0])
    }

    @Test func firstPlayableTrackSkipsAMissingFirstRow() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let gone = directory.url.appendingPathComponent("a.wav")
        let present = try ToneFile.make(named: "b", in: directory.url)
        let persistence = InMemoryLibraryPersistence(tracks: [Track(url: gone), Track(url: present)])
        let store = LibraryStore(persistence: persistence)
        await store.load()

        #expect(store.firstPlayableTrack?.id == store.tracks[1].id)
    }

    @Test func firstPlayableTrackIsNilWhenNothingCanPlay() async {
        let gone = [Track(url: URL(fileURLWithPath: "/Music/a.wav"))]
        let store = LibraryStore(persistence: InMemoryLibraryPersistence(tracks: gone))

        await store.load()

        #expect(store.firstPlayableTrack == nil)
    }

    @Test func refreshAvailabilityFlagsDeletedFile() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let store = LibraryStore(persistence: InMemoryLibraryPersistence())
        await store.add([file])
        #expect(store.tracks.map(\.isMissing) == [false])

        try FileManager.default.removeItem(at: file)
        store.refreshAvailability()
        #expect(store.tracks.map(\.isMissing) == [true])

        _ = try ToneFile.make(named: "a", in: directory.url)
        store.refreshAvailability()
        #expect(store.tracks.map(\.isMissing) == [false])
    }
}
