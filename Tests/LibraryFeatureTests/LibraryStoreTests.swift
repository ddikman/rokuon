import Foundation
import LibraryFeature
import RokuonTestSupport
import Testing

struct LibraryStoreTests {
    /// A store over an in-memory list. It saves 10 ms after a change unless a test says otherwise.
    private func makeStore(
        tracks: [Track] = [],
        saveDelay: Duration = .milliseconds(10),
    ) -> (store: LibraryStore, persistence: InMemoryLibraryPersistence) {
        let persistence = InMemoryLibraryPersistence(tracks: tracks)
        return (LibraryStore(persistence: persistence, saveDelay: saveDelay), persistence)
    }

    /// A store already holding three tracks, A, B and C. Their files do not exist; that does not matter to the list.
    private func makeStoreWithThreeTracks() async -> LibraryStore {
        let tracks = ["a", "b", "c"].map { Track(url: URL(fileURLWithPath: "/Music/\($0).wav"), duration: 10) }
        let (store, _) = makeStore(tracks: tracks)
        await store.load()
        return store
    }

    /// Whether `condition` becomes true within a second. This is the one place a test waits for the clock: saving is
    /// debounced by a real delay.
    private func becomesTrue(_ condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(1)
        while !condition() && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
        return condition()
    }

    // MARK: Adding

    @Test func addAppendsTracksWithDuration() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let first = try ToneFile.make(duration: 1, named: "a", in: directory.url)
        let second = try ToneFile.make(duration: 2, named: "b", in: directory.url)
        let (store, _) = makeStore()

        let result = await store.add([first, second])

        #expect(store.tracks.map(\.displayName) == ["a.wav", "b.wav"])
        let durations = store.tracks.compactMap(\.duration)
        #expect(durations.count == 2)
        #expect(abs(durations[0] - 1) < 0.1)
        #expect(abs(durations[1] - 2) < 0.1)
        #expect(result.added == store.tracks)
        #expect(result.alreadyPresent.isEmpty)
        #expect(result.failed.isEmpty)
        #expect(store.selection == Set(store.tracks.map(\.id)))
        #expect(store.scrollTarget == store.tracks.last?.id)
    }

    @Test func addingSameFileTwiceSelectsExisting() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let other = try ToneFile.make(named: "b", in: directory.url)
        let (store, _) = makeStore()
        await store.add([file, other])
        let existing = store.tracks[0]

        let result = await store.add([file])

        #expect(store.tracks.count == 2)
        #expect(result.added.isEmpty)
        #expect(result.alreadyPresent == [existing])
        #expect(store.selection == [existing.id])
        #expect(store.scrollTarget == existing.id)
    }

    @Test func addingSymlinkToListedFileDoesNotDuplicate() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let link = directory.url.appendingPathComponent("link.wav")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        let (store, _) = makeStore()
        await store.add([file])

        let result = await store.add([link])

        #expect(store.tracks.count == 1)
        #expect(result.added.isEmpty)
        #expect(result.alreadyPresent.map(\.id) == store.tracks.map(\.id))
        #expect(store.selection == [store.tracks[0].id])
    }

    @Test func addingFileBehindListedSymlinkDoesNotDuplicate() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let link = directory.url.appendingPathComponent("link.wav")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        let (store, _) = makeStore()
        await store.add([link])

        let result = await store.add([file])

        #expect(store.tracks.count == 1)
        #expect(result.added.isEmpty)
        #expect(result.alreadyPresent.map(\.id) == store.tracks.map(\.id))
    }

    @Test func addingSameFileTwiceInOneBatchAddsItOnce() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let link = directory.url.appendingPathComponent("link.wav")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        let (store, _) = makeStore()

        // The folder holds the file and the link to it, and the file is named again beside the folder.
        let result = await store.add([directory.url, file])

        #expect(store.tracks.count == 1)
        #expect(result.added == store.tracks)
        #expect(result.alreadyPresent.isEmpty)
    }

    @Test func addingNewAndListedFilesSelectsBoth() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let listed = try ToneFile.make(named: "a", in: directory.url)
        let new = try ToneFile.make(named: "b", in: directory.url)
        let (store, _) = makeStore()
        await store.add([listed])

        let result = await store.add([new, listed])

        #expect(store.tracks.map(\.displayName) == ["a.wav", "b.wav"])
        #expect(result.added.map(\.displayName) == ["b.wav"])
        #expect(result.alreadyPresent.map(\.displayName) == ["a.wav"])
        #expect(store.selection == Set(store.tracks.map(\.id)))
        #expect(store.scrollTarget == store.tracks.last?.id)
    }

    // MARK: The order of a batch
    //
    // `touched` names the rows a batch stands for, the new ones and the ones already listed together, in the order the
    // files were named, so the caller can tell which of them is the first file opened.

    @Test func theRowsOfABatchComeInTheOrderTheFilesWereNamed() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let first = try ToneFile.make(named: "a", in: directory.url)
        let second = try ToneFile.make(named: "b", in: directory.url)
        let third = try ToneFile.make(named: "c", in: directory.url)
        let (store, _) = makeStore()
        await store.add([first, third])

        let result = await store.add([third, second, first])

        // The list is a, c, b: the new row is appended, and the order of the batch is not the order of the list.
        #expect(store.tracks.map(\.displayName) == ["a.wav", "c.wav", "b.wav"])
        #expect(result.touched.map(\.displayName) == ["c.wav", "b.wav", "a.wav"])
        #expect(result.touched == [store.tracks[1], store.tracks[2], store.tracks[0]], "the rows of the list itself")
        #expect(result.added.map(\.displayName) == ["b.wav"])
        #expect(result.alreadyPresent.map(\.displayName) == ["c.wav", "a.wav"])
    }

    @Test func aListedFileNamedBeforeANewOneComesFirst() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let listed = try ToneFile.make(named: "a", in: directory.url)
        let new = try ToneFile.make(named: "b", in: directory.url)
        let (store, _) = makeStore()
        await store.add([listed])

        let result = await store.add([listed, new])

        #expect(result.touched.map(\.displayName) == ["a.wav", "b.wav"])
        #expect(result.added.map(\.displayName) == ["b.wav"])
    }

    @Test func aNewFileNamedBeforeAListedOneComesFirst() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let listed = try ToneFile.make(named: "a", in: directory.url)
        let new = try ToneFile.make(named: "b", in: directory.url)
        let (store, _) = makeStore()
        await store.add([listed])

        let result = await store.add([new, listed])

        #expect(result.touched.map(\.displayName) == ["b.wav", "a.wav"])
        #expect(result.added.map(\.displayName) == ["b.wav"])
    }

    /// A folder stands for the files inside it at the place where it is named.
    @Test func aFolderStandsForItsFilesWhereItIsNamed() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let listed = try ToneFile.make(named: "a", in: directory.url)
        let folder = directory.url.appendingPathComponent("Album", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        _ = try ToneFile.make(named: "one", in: folder)
        _ = try ToneFile.make(named: "two", in: folder)

        let (folderFirst, _) = makeStore()
        await folderFirst.add([listed])
        let afterTheFolder = await folderFirst.add([folder, listed])

        let (listedFirst, _) = makeStore()
        await listedFirst.add([listed])
        let beforeTheFolder = await listedFirst.add([listed, folder])

        #expect(afterTheFolder.touched.map(\.displayName) == ["one.wav", "two.wav", "a.wav"])
        #expect(beforeTheFolder.touched.map(\.displayName) == ["a.wav", "one.wav", "two.wav"])
    }

    /// A file macOS cannot open is not a row, so it is not the first file opened either.
    @Test func aFileThatCannotBeOpenedIsNotOneOfTheRows() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let fake = directory.url.appendingPathComponent("fake.mp3")
        try Data("This is a text file, not audio.\n".utf8).write(to: fake)
        let listed = try ToneFile.make(named: "a", in: directory.url)
        let new = try ToneFile.make(named: "b", in: directory.url)
        let (store, _) = makeStore()
        await store.add([listed])

        let result = await store.add([fake, listed, new])

        #expect(result.failed == [fake])
        #expect(result.touched.map(\.displayName) == ["a.wav", "b.wav"])
    }

    @Test func aBatchOfFilesThatCannotBeOpenedTouchesNoRow() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let fake = directory.url.appendingPathComponent("fake.mp3")
        try Data("This is a text file, not audio.\n".utf8).write(to: fake)
        let (store, _) = makeStore()

        let result = await store.add([fake])
        let nothing = await store.add([])

        #expect(result.touched.isEmpty)
        #expect(nothing.touched.isEmpty)
    }

    /// A file named twice, by two names for it, is one row at the place where it was named first.
    @Test func aFileNamedTwiceIsReportedOnceWhereItWasNamedFirst() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let other = try ToneFile.make(named: "b", in: directory.url)
        let link = directory.url.appendingPathComponent("link.wav")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        let (store, _) = makeStore()

        let result = await store.add([link, other, file])

        #expect(result.touched.map(\.displayName) == ["a.wav", "b.wav"])
        #expect(result.touched == result.added)
    }

    /// Two adds of the same new file at once: whichever finishes second finds the row made by the first, and reports
    /// that row as the one it touched.
    @Test func twoAddsOfTheSameNewFileTouchTheSameRow() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let (store, _) = makeStore()

        async let firstAdd = store.add([file])
        async let secondAdd = store.add([file])
        let results = await [firstAdd, secondAdd]

        #expect(store.tracks.count == 1)
        #expect(results.map(\.touched) == [store.tracks, store.tracks])
        #expect(results.flatMap(\.added) == store.tracks, "one of them made the row")
        #expect(results.flatMap(\.alreadyPresent) == store.tracks, "the other found it")
    }

    @Test func addExpandsFolders() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let folder = directory.url.appendingPathComponent("Album", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        _ = try ToneFile.make(named: "one", in: folder)
        _ = try ToneFile.make(named: "two", in: folder)
        try Data("not audio".utf8).write(to: folder.appendingPathComponent("notes.txt"))
        let (store, _) = makeStore()

        let result = await store.add([folder])

        #expect(store.tracks.map(\.displayName) == ["one.wav", "two.wav"])
        #expect(result.failed.isEmpty)
    }

    @Test func addSkipsUnreadableFiles() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let fake = directory.url.appendingPathComponent("fake.mp3")
        try Data("This is a text file, not audio.\n".utf8).write(to: fake)
        let good = try ToneFile.make(named: "good", in: directory.url)
        let (store, _) = makeStore()

        let result = await store.add([fake, good])

        #expect(store.tracks.map(\.displayName) == ["good.wav"])
        #expect(result.failed == [fake])
        #expect(store.statusMessage == "1 file couldn't be opened")

        store.dismissStatus()
        #expect(store.statusMessage == nil)

        let second = directory.url.appendingPathComponent("fake2.mp3")
        try Data("Also not audio.\n".utf8).write(to: second)
        await store.add([fake, second])
        #expect(store.statusMessage == "2 files couldn't be opened")
    }

    @Test func addingOnlyUnreadableFilesLeavesTheSelectionAlone() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let good = try ToneFile.make(named: "good", in: directory.url)
        let fake = directory.url.appendingPathComponent("fake.mp3")
        try Data("This is a text file, not audio.\n".utf8).write(to: fake)
        let (store, _) = makeStore()
        await store.add([good])
        let selected = store.selection

        let result = await store.add([fake])

        #expect(result.added.isEmpty)
        #expect(result.alreadyPresent.isEmpty)
        #expect(store.selection == selected)
        #expect(store.tracks.count == 1)
    }

    @Test func addCreatesBookmarks() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let first = try ToneFile.make(named: "a", in: directory.url)
        let second = try ToneFile.make(named: "b", in: directory.url)
        let (store, _) = makeStore()

        await store.add([first, second])

        #expect(store.tracks.count == 2)
        #expect(store.tracks.allSatisfy { $0.bookmark != nil })
    }

    // MARK: Removing and moving

    @Test func removeTakesRowsOffTheListOnly() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let first = try ToneFile.make(named: "a", in: directory.url)
        let second = try ToneFile.make(named: "b", in: directory.url)
        let (store, _) = makeStore()
        await store.add([first, second])
        let removed = store.tracks[0]
        let kept = store.tracks[1]

        store.remove([removed.id])

        #expect(store.tracks == [kept])
        #expect(store.selection == [kept.id])
        #expect(store.track(removed.id) == nil)
        #expect(FileManager.default.fileExists(atPath: first.path))
        #expect(FileManager.default.fileExists(atPath: second.path))
    }

    @Test func moveReorders() async {
        let store = await makeStoreWithThreeTracks()
        let names = store.tracks.map(\.displayName)

        store.move(fromOffsets: [0], toOffset: 3)

        #expect(names == ["a.wav", "b.wav", "c.wav"])
        #expect(store.tracks.map(\.displayName) == ["b.wav", "c.wav", "a.wav"])
    }

    @Test func selectedTracksAreInListOrder() async {
        let store = await makeStoreWithThreeTracks()
        let ids = store.tracks.map(\.id)

        store.selection = [ids[2], ids[0]]

        #expect(store.selectedTracks.map(\.id) == [ids[0], ids[2]])
    }

    // MARK: Summary

    @Test(
        arguments: [
            ([], "No tracks"),
            ([200], "1 track · 3 min"),
            ([10, 10, 10, 20], "4 tracks · 50 sec"),
            ([3000, 600, 300], "3 tracks · 1 hr 5 min"),
            // A track with no known length still counts, and adds nothing.
            ([nil, 30], "2 tracks · 30 sec"),
        ] as [([TimeInterval?], String)]
    )
    func summaryWording(durations: [TimeInterval?], expected: String) async {
        let tracks = durations.enumerated()
            .map { index, duration in
                Track(url: URL(fileURLWithPath: "/Music/\(index).wav"), duration: duration)
            }
        let (store, _) = makeStore(tracks: tracks)
        await store.load()

        #expect(store.summary == expected)
    }

    // MARK: Saving

    @Test func changesAreSavedAfterTheDelay() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let (store, persistence) = makeStore()

        await store.add([file])

        let saved = await becomesTrue { persistence.saved.count == 1 }
        #expect(saved)
        #expect(persistence.saved.map(\.displayName) == ["a.wav"])
    }

    @Test func flushSavesImmediately() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let (store, persistence) = makeStore(saveDelay: .seconds(60))
        await store.add([file])
        #expect(persistence.saveCount == 0)

        store.flush()

        #expect(persistence.saveCount == 1)
        #expect(persistence.saved.map(\.displayName) == ["a.wav"])
    }

    /// Reading or writing the list can fail, and the list in memory carries on.
    @Test func aFailingPersistenceDoesNotDisturbTheList() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let store = LibraryStore(persistence: FailingPersistence(), saveDelay: .seconds(60))

        await store.load()
        #expect(store.tracks.isEmpty)

        await store.add([file])
        store.flush()

        #expect(store.tracks.map(\.displayName) == ["a.wav"])
        #expect(store.statusMessage == nil)
    }
}

/// A list that cannot be read or written.
private nonisolated struct FailingPersistence: LibraryPersistence {
    struct Failure: Error {}

    func load() throws -> [Track] {
        throw Failure()
    }

    func save(_ tracks: [Track]) throws {
        throw Failure()
    }
}
