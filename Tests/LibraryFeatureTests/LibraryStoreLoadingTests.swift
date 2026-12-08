import Foundation
import LibraryFeature
import RokuonTestSupport
import Synchronization
import Testing

/// A persistence whose `load()` stays inside the call until the test lets it go, the way a slow disk or a stalled
/// network volume would hold the first read, so that a test can act while the saved list is half read. It counts the
/// reads and keeps what is saved like `InMemoryLibraryPersistence`.
///
/// A read held here keeps one thread of the pool the tests run on. Only `LibraryStoreLoadingTests.GatedReads` uses
/// this, and it runs its tests one at a time; see there for why.
private nonisolated final class GatedPersistence: LibraryPersistence {
    /// How many reads are held, in all the persistences there are, at this moment.
    private static let held = Mutex(0)
    /// How long a read stays held when the test never lets it go, in seconds. No test is meant to take nearly as long.
    private static let longestHold = 30

    private let inner: InMemoryLibraryPersistence
    private let reads = Mutex(0)
    private let gate = DispatchSemaphore(value: 0)
    private let entries: AsyncStream<Void>
    private let entered: AsyncStream<Void>.Continuation

    init(tracks: [Track]) {
        inner = InMemoryLibraryPersistence(tracks: tracks)
        let stream = AsyncStream.makeStream(of: Void.self)
        entries = stream.stream
        entered = stream.continuation
    }

    var loadCount: Int { reads.withLock { $0 } }
    var saved: [Track] { inner.saved }
    var saveCount: Int { inner.saveCount }

    func load() throws -> [Track] {
        reads.withLock { $0 += 1 }
        entered.yield()
        let heldNow = Self.held.withLock { count -> Int in
            count += 1
            return count
        }
        defer { Self.held.withLock { $0 -= 1 } }
        if heldNow > 1 {
            Issue.record("\(heldNow) reads are held at once; a small machine has no thread left to let them go")
        }
        // A test that never opens the gate must not keep this thread, and with it the rest of the run, for ever.
        if gate.wait(timeout: .now() + .seconds(Self.longestHold)) == .timedOut {
            Issue.record("The gate was not opened within \(Self.longestHold) s; the read was let go to free the thread")
        }
        gate.signal()  // Once open, the gate stays open for every read that follows.
        return try inner.load()
    }

    func save(_ tracks: [Track]) throws {
        try inner.save(tracks)
    }

    /// Returns once a `load()` is inside the call, so the test knows the read is under way.
    func loadIsInFlight() async {
        var calls = entries.makeAsyncIterator()
        _ = await calls.next()
    }

    /// Lets the read that is held go, and any that come after it.
    func open() {
        gate.signal()
    }
}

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

    // MARK: Reading the saved list once
    //
    // A file can be opened before the app has finished starting, from Finder or from the Dock: `add` and `flush()` can
    // then meet a saved list that has not been read, or is being read this very moment.

    /// `add` reads the saved list itself when nothing has asked for it yet.
    @Test func addWithoutLoadKeepsTheSavedList() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let old = try ToneFile.make(named: "old", in: directory.url)
        let new = try ToneFile.make(named: "new", in: directory.url)
        let store = LibraryStore(persistence: InMemoryLibraryPersistence(tracks: [Track(url: old)]))

        let result = await store.add([new])

        #expect(store.tracks.map(\.displayName) == ["old.wav", "new.wav"])
        #expect(result.added.map(\.displayName) == ["new.wav"])
    }

    /// Quitting right after launch, before anything has asked for the saved list.
    @Test func flushBeforeLoadWritesNothing() {
        let persistence = InMemoryLibraryPersistence(tracks: [Track(url: URL(fileURLWithPath: "/Music/old.wav"))])
        let store = LibraryStore(persistence: persistence)

        store.flush()

        #expect(persistence.saveCount == 0)
        #expect(persistence.saved.map(\.displayName) == ["old.wav"])
    }

    /// The other half of the rule: once the list has been read, `flush()` writes it.
    @Test func flushAfterLoadWritesTheList() async {
        let persistence = InMemoryLibraryPersistence(tracks: [Track(url: URL(fileURLWithPath: "/Music/old.wav"))])
        let store = LibraryStore(persistence: persistence)
        await store.load()

        store.flush()

        #expect(persistence.saveCount == 1)
        #expect(persistence.saved.map(\.displayName) == ["old.wav"])
    }

    // MARK: Reads held half done

    /// The tests that use a `GatedPersistence`: they hold the read of the saved list half done, or count the reads.
    ///
    /// A held read keeps a thread of the pool the tests run on until its test lets it go, and that test needs a free
    /// thread of the pool to get as far as letting it go. A machine with few cores has few threads, so with three
    /// reads held at once on three threads nothing in the run can go on until the gates give up: each lets its read go
    /// after 30 s and records an issue, so the run stalls for that long and then fails. These tests therefore run one
    /// at a time, each holding one read: one thread of a pool that has at least two. `GatedPersistence` records an
    /// issue as soon as a second read is held while one already is, so that a gated test put outside this suite fails
    /// on any machine and not only on a small one.
    @Suite(.serialized)
    struct GatedReads {
        /// A file opened while the list is still being read ends up after the saved rows, the result names the row that
        /// is in the list, and that row is selected. That is the end state of the two overlapping, and it is all this
        /// checks: it comes out the same if `add` does not wait for the read and its file just takes longer to prepare
        /// than the read takes to finish, so taking that wait out of `add` leaves this test passing.
        /// `addWithoutLoadKeepsTheSavedList` is the test that fails when `add` stops waiting for the read.
        @Test func addDuringLoadIsKept() async throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }
            let old = try ToneFile.make(named: "old", in: directory.url)
            let new = try ToneFile.make(named: "new", in: directory.url)
            let persistence = GatedPersistence(tracks: [Track(url: old)])
            defer { persistence.open() }
            let store = LibraryStore(persistence: persistence, saveDelay: .seconds(60))

            let loading = Task { await store.load() }
            await persistence.loadIsInFlight()
            let adding = Task { await store.add([new]) }
            persistence.open()
            await loading.value
            let result = await adding.value

            #expect(store.tracks.map(\.displayName) == ["old.wav", "new.wav"])
            #expect(result.added == Array(store.tracks.dropFirst()), "the result must name the row in the list")
            #expect(store.selection == Set(store.tracks.dropFirst().map(\.id)))
        }

        /// Quitting while a slow disk is still being read must not replace the saved list with the empty one in
        /// memory.
        @Test func flushDuringLoadDoesNotOverwriteTheSavedList() async {
            let old = Track(url: URL(fileURLWithPath: "/Music/old.wav"))
            let persistence = GatedPersistence(tracks: [old])
            defer { persistence.open() }
            let store = LibraryStore(persistence: persistence, saveDelay: .seconds(60))
            let loading = Task { await store.load() }
            await persistence.loadIsInFlight()

            store.flush()

            #expect(persistence.saveCount == 0)
            #expect(persistence.saved.map(\.displayName) == ["old.wav"])
            persistence.open()
            await loading.value
            #expect(store.tracks.map(\.displayName) == ["old.wav"])
        }

        /// `load()` means the saved list has been read. A second call finds it so, and must not read it again over the
        /// rows added since.
        @Test func loadTwiceReadsOnce() async throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }
            let old = try ToneFile.make(named: "old", in: directory.url)
            let new = try ToneFile.make(named: "new", in: directory.url)
            let persistence = GatedPersistence(tracks: [Track(url: old)])
            persistence.open()
            let store = LibraryStore(persistence: persistence, saveDelay: .seconds(60))

            await store.load()
            await store.add([new])
            await store.load()

            #expect(store.tracks.map(\.displayName) == ["old.wav", "new.wav"])
            #expect(persistence.loadCount == 1)
        }

        /// Two calls that overlap share the one read.
        @Test func overlappingLoadsReadOnce() async {
            let old = Track(url: URL(fileURLWithPath: "/Music/old.wav"))
            let persistence = GatedPersistence(tracks: [old])
            defer { persistence.open() }
            let store = LibraryStore(persistence: persistence)
            let first = Task { await store.load() }
            await persistence.loadIsInFlight()
            let second = Task { await store.load() }
            persistence.open()
            await first.value
            await second.value

            #expect(store.tracks.map(\.displayName) == ["old.wav"])
            #expect(persistence.loadCount == 1)
        }
    }
}
