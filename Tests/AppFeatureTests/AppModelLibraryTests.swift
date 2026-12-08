import ConverterFeature
import Foundation
import LibraryFeature
import Testing

@testable import AppFeature

/// What `AppModel` does with the list: files opened into it, rows removed from it, and the rows handed on to the
/// converter and to Finder.
@Suite(.timeLimit(.minutes(1)))
struct AppModelLibraryTests {
    // MARK: Opening

    @Test func openAddsAndPlaysFirst() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a", "b"])

        await harness.model.open(files, playFirst: true)

        #expect(harness.library.tracks.map(\.displayName) == ["a.wav", "b.wav"])
        let first = try #require(harness.library.tracks.first)
        #expect(harness.model.nowPlayingID == first.id)
        #expect(harness.player.currentURL == first.url)
        #expect(harness.player.status == .playing)
    }

    @Test func openWithoutPlayFirstOnlyAdds() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a", "b"])

        await harness.model.open(files, playFirst: false)

        #expect(harness.library.tracks.count == 2)
        #expect(harness.model.nowPlayingID == nil)
        #expect(harness.player.status == .idle)
        #expect(harness.playback.loadedURL == nil)
    }

    @Test func openingAListedFilePlaysTheExistingRow() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        // The file as Finder names it, not as the list keeps it.
        let again = harness.files.url.appendingPathComponent("b.wav")

        await harness.model.open([again], playFirst: true)

        #expect(harness.library.tracks.map(\.id) == tracks.map(\.id), "no second row for the same file")
        #expect(harness.model.nowPlayingID == tracks[1].id)
        #expect(harness.player.status == .playing)
        #expect(harness.library.selection == [tracks[1].id])
    }

    @Test func openingAListedFileWithoutPlayFirstOnlySelectsIt() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])

        await harness.model.open([tracks[0].url], playFirst: false)

        #expect(harness.library.tracks.count == 2)
        #expect(harness.library.selection == [tracks[0].id])
        #expect(harness.model.nowPlayingID == nil)
    }

    /// Spec 3.1: Finder's Open With and a drop on the Dock icon start playing the first file opened. A file that is
    /// listed already is as much a file opened as a new one, so it plays when it comes first.
    @Test func openingAListedFileFirstAndThenNewOnesPlaysTheListedRow() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        let files = try harness.makeFiles(["b", "c"])

        await harness.model.open([tracks[0].url] + files, playFirst: true)

        #expect(harness.library.tracks.map(\.displayName) == ["a.wav", "b.wav", "c.wav"])
        #expect(harness.model.nowPlayingID == tracks[0].id)
        #expect(harness.player.status == .playing)
    }

    @Test func openingNewFilesFirstAndThenAListedOnePlaysTheFirstNewRow() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        let files = try harness.makeFiles(["b", "c"])

        await harness.model.open(files + [tracks[0].url], playFirst: true)

        #expect(harness.library.tracks.map(\.displayName) == ["a.wav", "b.wav", "c.wav"])
        let firstNew = try #require(harness.library.tracks.dropFirst().first)
        #expect(harness.model.nowPlayingID == firstNew.id)
        #expect(harness.player.status == .playing)
    }

    /// A file that cannot be opened is not a file opened: the first one that can be is the one that plays.
    @Test func openingAFileThatCannotBeOpenedFirstPlaysTheNextOne() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        let files = try harness.makeFiles(["b"])
        let notAudio = harness.files.url.appendingPathComponent("notes.wav")
        try Data("not audio".utf8).write(to: notAudio)

        await harness.model.open([notAudio, tracks[0].url] + files, playFirst: true)

        #expect(harness.library.statusMessage == "1 file couldn't be opened")
        #expect(harness.library.tracks.map(\.displayName) == ["a.wav", "b.wav"])
        #expect(harness.model.nowPlayingID == tracks[0].id)
    }

    @Test func openingFilesThatCannotBeOpenedPlaysNothing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let notAudio = harness.files.url.appendingPathComponent("notes.wav")
        try Data("not audio".utf8).write(to: notAudio)

        await harness.model.open([notAudio], playFirst: true)

        #expect(harness.library.tracks.isEmpty)
        #expect(harness.library.statusMessage == "1 file couldn't be opened")
        #expect(harness.model.nowPlayingID == nil)
        #expect(harness.player.errorMessage == nil)
    }

    @Test func openingNothingDoesNothing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        harness.model.play(tracks[0])

        await harness.model.open([], playFirst: true)

        #expect(harness.model.nowPlayingID == tracks[0].id, "what plays keeps playing")
    }

    @Test func openBeforeStartKeepsTheSavedList() async throws {
        let harness = try AppHarness(saved: ["a"])
        defer { harness.tearDown() }
        let b = try harness.makeFiles(["b"])

        await harness.model.open(b, playFirst: true)
        await harness.model.start()

        #expect(harness.library.tracks.map(\.displayName) == ["a.wav", "b.wav"])
        let listedB = try #require(harness.library.tracks.last)
        #expect(harness.model.nowPlayingID == listedB.id)
        harness.library.flush()
        #expect(harness.persistence.saved.map(\.displayName) == ["a.wav", "b.wav"])
    }

    @Test func openAlongsideStartKeepsTheSavedList() async throws {
        let harness = try AppHarness(saved: ["a"])
        defer { harness.tearDown() }
        let b = try harness.makeFiles(["b"])

        async let started: Void = harness.model.start()
        async let opened: Void = harness.model.open(b, playFirst: true)
        _ = await (started, opened)

        #expect(harness.library.tracks.map(\.displayName) == ["a.wav", "b.wav"])
        let listedB = try #require(harness.library.tracks.last)
        #expect(harness.model.nowPlayingID == listedB.id)
        harness.library.flush()
        #expect(harness.persistence.saved.map(\.displayName) == ["a.wav", "b.wav"])
    }

    @Test func startLoadsTheSavedList() async throws {
        let harness = try AppHarness(saved: ["a", "b"])
        defer { harness.tearDown() }

        await harness.model.start()

        #expect(harness.library.tracks.map(\.displayName) == ["a.wav", "b.wav"])
        #expect(harness.model.nowPlayingID == nil, "a launch plays nothing")
        #expect(harness.player.status == .idle)
    }

    // MARK: Removing

    @Test func removingThePlayingTrackStopsPlayback() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.model.play(tracks[0])

        harness.model.remove([tracks[0].id])

        #expect(harness.player.status == .idle)
        #expect(harness.player.currentURL == nil)
        #expect(harness.model.nowPlayingID == nil)
        #expect(harness.library.tracks.map(\.id) == [tracks[1].id])
        #expect(FileManager.default.fileExists(atPath: tracks[0].url.path), "removing is from the list only")
    }

    @Test func removingAnotherTrackKeepsPlaying() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.model.play(tracks[0])
        harness.playback.advance(by: 3)

        harness.model.remove([tracks[1].id])

        #expect(harness.player.status == .playing)
        #expect(harness.model.nowPlayingID == tracks[0].id)
        #expect(harness.playback.loadedURL == tracks[0].url)
        #expect(harness.playback.currentTime == 3, "playback was not restarted")
        #expect(harness.library.tracks.map(\.id) == [tracks[0].id, tracks[2].id])
    }

    @Test func removingAPausedTrackStopsIt() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.model.play(tracks[1])
        harness.model.playPause()
        #expect(harness.player.status == .paused)

        harness.model.remove([tracks[1].id])

        #expect(harness.player.status == .idle)
        #expect(harness.model.nowPlayingID == nil)
    }

    @Test func removingSeveralTracksIncludingThePlayingOneStopsPlayback() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.model.play(tracks[1])

        harness.model.remove([tracks[0].id, tracks[1].id])

        #expect(harness.player.status == .idle)
        #expect(harness.library.tracks.map(\.id) == [tracks[2].id])
    }

    @Test func removeSelectionRemovesTheSelectedRowsFromTheList() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.library.selection = [tracks[0].id, tracks[2].id]

        harness.model.removeSelection()

        #expect(harness.library.tracks.map(\.id) == [tracks[1].id])
        #expect(harness.library.selection.isEmpty)
        #expect(tracks.allSatisfy { FileManager.default.fileExists(atPath: $0.url.path) })
    }

    @Test func removeSelectionStopsThePlayingTrackWhenItIsSelected() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.model.play(tracks[0])
        harness.library.selection = [tracks[0].id]

        harness.model.removeSelection()

        #expect(harness.player.status == .idle)
        #expect(harness.model.nowPlayingID == nil)
    }

    @Test func removeSelectionWithNothingSelectedChangesNothing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.model.play(tracks[0])
        harness.library.selection = []

        harness.model.removeSelection()

        #expect(harness.library.tracks.count == 2)
        #expect(harness.player.status == .playing)
    }

    // MARK: Converting

    @Test func convertSelectionSendsURLsInListOrder() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.library.selection = [tracks[2].id, tracks[0].id]

        harness.model.convertSelection(to: .flac)
        await harness.converter.waitUntilIdle()

        #expect(harness.conversion.requests.map(\.source) == [tracks[0].url, tracks[2].url])
        #expect(harness.conversion.requests.map(\.format) == [.flac, .flac])
    }

    @Test func convertLeavesOutMissingTracks() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        try FileManager.default.removeItem(at: tracks[1].url)
        harness.library.refreshAvailability()

        harness.model.convert(Set(tracks.map(\.id)), to: .aiff)
        await harness.converter.waitUntilIdle()

        #expect(harness.conversion.requests.map(\.source) == [tracks[0].url, tracks[2].url])
        #expect(harness.conversion.requests.map(\.format) == [.aiff, .aiff])
    }

    @Test func convertWithNothingToConvertDoesNothing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        try FileManager.default.removeItem(at: tracks[0].url)
        harness.library.refreshAvailability()
        harness.library.selection = [tracks[0].id]

        harness.model.convertSelection(to: .wav)
        harness.model.convert([], to: .wav)
        harness.model.convert([UUID()], to: .wav)
        await harness.converter.waitUntilIdle()

        #expect(harness.conversion.requests.isEmpty)
        #expect(harness.converter.status == .idle)
    }

    @Test func conversionSourcesAreTheSelectedRowsInListOrderWithoutMissingOnes() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        try FileManager.default.removeItem(at: tracks[0].url)
        harness.library.refreshAvailability()
        harness.library.selection = [tracks[2].id, tracks[1].id, tracks[0].id]

        // What the menus hand to the Convert To items, so that they convert what `convertSelection` would.
        #expect(harness.model.conversionSources(for: harness.library.selection) == [tracks[1].url, tracks[2].url])
    }

    // MARK: Showing in Finder

    @Test func revealSelectionPassesURLsInListOrder() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.library.selection = [tracks[2].id, tracks[0].id]

        harness.model.revealSelection()

        #expect(harness.revealed.calls == [[tracks[0].url, tracks[2].url]])
    }

    @Test func revealPassesTheGivenRowsInListOrder() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])

        harness.model.reveal([tracks[2].id, tracks[1].id])

        #expect(harness.revealed.calls == [[tracks[1].url, tracks[2].url]])
    }

    @Test func revealLeavesOutMissingTracks() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        try FileManager.default.removeItem(at: tracks[0].url)
        harness.library.refreshAvailability()

        harness.model.reveal(Set(tracks.map(\.id)))

        #expect(harness.revealed.calls == [[tracks[1].url]])
    }

    @Test func revealWithNothingToShowAsksFinderForNothing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        harness.library.selection = []

        harness.model.revealSelection()
        harness.model.reveal([UUID()])
        try FileManager.default.removeItem(at: tracks[0].url)
        harness.library.refreshAvailability()
        harness.model.reveal([tracks[0].id])

        #expect(harness.revealed.calls.isEmpty)
    }
}
