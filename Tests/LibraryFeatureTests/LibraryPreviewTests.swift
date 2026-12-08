import Foundation
import LibraryFeature
import RokuonTestSupport
import Testing

/// The preview factory is what the preview renderer and other modules' tests build their lists from, so what it
/// promises is pinned here.
struct LibraryPreviewTests {
    @Test func theDefaultStoreHoldsTheFourRowsOfTheSpec() {
        let store = LibraryStore.preview()

        #expect(store.tracks.map(\.displayName) == LibraryStore.sampleRows.map(\.name))
        #expect(store.tracks.map(\.duration) == LibraryStore.sampleRows.map { Optional($0.duration) })
        #expect(store.summary == "4 tracks · 50 sec")
        #expect(store.selection.isEmpty)
        #expect(store.tracks.allSatisfy { !$0.isMissing })
    }

    @Test func rowsAreMarkedByTheirPosition() {
        let store = LibraryStore.preview(missing: [1], selected: [0, 2])

        #expect(store.tracks.map(\.isMissing) == [false, true, false, false])
        #expect(store.selection == [store.tracks[0].id, store.tracks[2].id])
    }

    @Test func positionsOutsideTheRowsAreIgnored() {
        let store = LibraryStore.preview(missing: [9], selected: [-1, 4])

        #expect(store.tracks.allSatisfy { !$0.isMissing })
        #expect(store.selection.isEmpty)
    }

    @Test func rowsWithTheSameNameAreStillTwoRows() {
        let store = LibraryStore.preview()

        #expect(store.tracks[2].displayName == store.tracks[3].displayName)
        #expect(store.tracks[2].id != store.tracks[3].id)
        #expect(store.tracks[2].url != store.tracks[3].url)
    }

    @Test func noRowsMakeAnEmptyStore() {
        let store = LibraryStore.preview([])

        #expect(store.tracks.isEmpty)
        #expect(store.summary == "No tracks")
    }

    @Test func givenRowsKeepTheirOrderAndLengths() {
        let store = LibraryStore.preview([("b.wav", 20), ("a.wav", 10)])

        #expect(store.tracks.map(\.displayName) == ["b.wav", "a.wav"])
        #expect(store.tracks.map(\.duration) == [20, 10])
    }

    /// `load()` would look for the files, which do not exist, and mark every row missing. The factory must hand back a
    /// store that needs no loading, and one that goes on working like any other.
    @Test func theStoreIsUsableWithoutLoading() {
        let store = LibraryStore.preview()
        let first = store.tracks[0]

        store.remove([first.id])

        #expect(store.tracks.count == 3)
        #expect(store.track(first.id) == nil)
        #expect(store.firstPlayableTrack == store.tracks[0])
    }

    /// An `add` first reads the saved list, unless the store counts as read already. The preview rows have no files, so
    /// reading them would mark every one missing, and the rows that were shown would be swapped for those.
    @Test func addingToAPreviewStoreLeavesItsRowsAlone() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "new", in: directory.url)
        let store = LibraryStore.preview()
        let rows = store.tracks

        await store.add([file])

        #expect(Array(store.tracks.prefix(rows.count)) == rows)
        #expect(store.tracks.count == rows.count + 1)
    }
}
