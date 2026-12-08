import Foundation
import LibraryFeature
import PlayerFeature
import Testing

@testable import AppFeature

/// What `AppModel` does between the list and the player: which row plays, what comes next, and what a file that cannot
/// be played does. Time moves by hand: `playback.advance(by:)` plays, `ticker.fire()` lets the player look at the clock.
@Suite(.timeLimit(.minutes(1)))
struct AppModelPlaybackTests {
    // MARK: Playing

    @Test func playSetsNowPlaying() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])

        harness.model.play(tracks[1])

        #expect(harness.model.nowPlayingID == tracks[1].id)
        #expect(harness.player.currentURL == tracks[1].url)
        #expect(harness.player.status == .playing)
    }

    @Test func nowPlayingIsNilWheneverThePlayerHasNoFile() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        #expect(harness.model.nowPlayingID == nil)
        harness.model.play(tracks[0])
        #expect(harness.model.nowPlayingID == tracks[0].id)

        harness.player.stop()

        #expect(harness.model.nowPlayingID == nil)
    }

    @Test func finishedTrackAdvances() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.model.play(tracks[0])

        harness.playback.advance(by: 10)

        #expect(harness.model.nowPlayingID == tracks[1].id)
        #expect(harness.player.currentURL == tracks[1].url)
        #expect(harness.player.status == .playing)
    }

    @Test func lastTrackFinishingStops() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.model.play(tracks[2])

        harness.playback.advance(by: 10)

        #expect(harness.player.status != .playing)
        #expect(harness.model.nowPlayingID == tracks[2].id)
        #expect(harness.player.errorMessage == nil)
    }

    @Test func aTrackFinishingSkipsMissingFiles() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        try FileManager.default.removeItem(at: tracks[1].url)
        harness.library.refreshAvailability()
        harness.model.play(tracks[0])

        harness.playback.advance(by: 10)

        #expect(harness.model.nowPlayingID == tracks[2].id)
    }

    @Test func fileFailingMidPlayStopsWithoutAdvancing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.model.play(tracks[0])

        harness.playback.simulateFailure()

        #expect(harness.player.errorMessage == "Couldn't play \(tracks[0].displayName).")
        #expect(harness.player.status == .idle)
        #expect(harness.model.nowPlayingID == nil)
        #expect(harness.playback.loadedURL == nil, "the next file must not have been started")
    }

    @Test func aNextTrackThatCannotBePlayedStopsThereAndSkipsNothing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.playback.failingURLs = [tracks[1].url]
        harness.model.play(tracks[0])

        harness.playback.advance(by: 10)

        #expect(harness.player.errorMessage == "Couldn't play \(tracks[1].displayName).")
        #expect(harness.player.status == .idle)
        #expect(harness.model.nowPlayingID == nil)
        #expect(harness.playback.loadedURL == nil, "the row after the one that failed must not have been started")
    }

    // MARK: Next and previous

    @Test func nextAndPreviousMoveThroughTheList() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.model.play(tracks[0])

        harness.model.next()
        #expect(harness.model.nowPlayingID == tracks[1].id)
        #expect(harness.player.status == .playing)
        harness.model.next()
        #expect(harness.model.nowPlayingID == tracks[2].id)

        harness.model.previous()
        #expect(harness.model.nowPlayingID == tracks[1].id)
        harness.model.previous()
        #expect(harness.model.nowPlayingID == tracks[0].id)
    }

    @Test func nextOnLastDoesNothing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.model.play(tracks[2])
        harness.playback.advance(by: 4)
        harness.ticker.fire()

        harness.model.next()

        #expect(harness.model.nowPlayingID == tracks[2].id)
        #expect(harness.player.status == .playing)
        #expect(harness.player.currentTime == 4, "the last track must keep playing where it was")
    }

    @Test func canGoNextIsFalseOnTheLastTrackAndWhenNothingPlays() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        #expect(!harness.model.canGoNext, "nothing plays")

        harness.model.play(tracks[1])
        #expect(harness.model.canGoNext)
        harness.model.play(tracks[2])
        #expect(!harness.model.canGoNext, "the last track has nothing after it")
    }

    @Test func canGoNextIsFalseWhenOnlyMissingFilesFollow() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        try FileManager.default.removeItem(at: tracks[1].url)
        harness.library.refreshAvailability()

        harness.model.play(tracks[0])

        #expect(!harness.model.canGoNext)
    }

    @Test func canGoPreviousIsTrueWhileAFileIsLoaded() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        #expect(!harness.model.canGoPrevious, "nothing plays")

        harness.model.play(tracks[0])
        // Previous on the first track restarts it, so there is always something for it to do.
        #expect(harness.model.canGoPrevious)
    }

    @Test func nextSkipsMissingFiles() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        try FileManager.default.removeItem(at: tracks[1].url)
        harness.library.refreshAvailability()
        harness.model.play(tracks[0])

        harness.model.next()

        #expect(harness.model.nowPlayingID == tracks[2].id)
    }

    @Test func previousSkipsMissingFiles() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        try FileManager.default.removeItem(at: tracks[1].url)
        harness.library.refreshAvailability()
        harness.model.play(tracks[2])

        harness.model.previous()

        #expect(harness.model.nowPlayingID == tracks[0].id)
    }

    @Test func previousRestartsAfterThreeSeconds() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.model.play(tracks[1])
        harness.playback.advance(by: 4)
        harness.ticker.fire()
        #expect(harness.player.currentTime == 4)

        harness.model.previous()

        #expect(harness.model.nowPlayingID == tracks[1].id)
        #expect(harness.player.currentTime == 0)
        #expect(harness.player.status == .playing)
    }

    @Test func previousGoesBackWithinThreeSeconds() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.model.play(tracks[1])
        harness.playback.advance(by: 2)
        harness.ticker.fire()

        harness.model.previous()

        #expect(harness.model.nowPlayingID == tracks[0].id)
        #expect(harness.player.currentURL == tracks[0].url)
        #expect(harness.player.currentTime == 0)
    }

    @Test func previousOnExactlyThreeSecondsGoesBack() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.model.play(tracks[1])
        harness.playback.advance(by: 3)
        harness.ticker.fire()

        harness.model.previous()

        // "More than 3 seconds in" restarts; three on the dot is not more.
        #expect(harness.model.nowPlayingID == tracks[0].id)
    }

    @Test func previousOnFirstTrackRestartsIt() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.model.play(tracks[0])
        harness.playback.advance(by: 2)
        harness.ticker.fire()

        harness.model.previous()

        #expect(harness.model.nowPlayingID == tracks[0].id)
        #expect(harness.player.currentTime == 0)
        #expect(harness.player.status == .playing)
    }

    @Test func previousKeepsAPausedTrackPaused() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.model.play(tracks[1])
        harness.playback.advance(by: 4)
        harness.ticker.fire()
        harness.model.playPause()

        harness.model.previous()

        #expect(harness.model.nowPlayingID == tracks[1].id)
        #expect(harness.player.currentTime == 0)
        #expect(harness.player.status == .paused)
    }

    // MARK: Play and pause

    @Test func playPauseWhenIdlePlaysSelectionElseFirst() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.library.selection = []

        harness.model.playPause()
        #expect(harness.model.nowPlayingID == tracks[0].id, "nothing is selected: the first track plays")

        harness.player.stop()
        harness.library.selection = [tracks[2].id]
        harness.model.playPause()
        #expect(harness.model.nowPlayingID == tracks[2].id, "the selected track plays")
    }

    @Test func playPauseWhenIdlePlaysTheFirstOfSeveralSelectedRowsInListOrder() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.library.selection = [tracks[2].id, tracks[1].id]

        harness.model.playPause()

        #expect(harness.model.nowPlayingID == tracks[1].id)
    }

    @Test func playPauseWhenIdleSkipsAMissingFirstTrack() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        try FileManager.default.removeItem(at: tracks[0].url)
        harness.library.refreshAvailability()
        harness.library.selection = []

        harness.model.playPause()

        #expect(harness.model.nowPlayingID == tracks[1].id)
    }

    @Test func playPauseWithAnEmptyListDoesNothing() throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }

        harness.model.playPause()

        #expect(harness.player.status == .idle)
        #expect(harness.player.errorMessage == nil)
    }

    @Test func canPlayPauseIsFalseWithNothingToPlay() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        #expect(!harness.model.canPlayPause, "an empty list")

        let tracks = try await harness.addTracks(["a"])
        #expect(harness.model.canPlayPause, "a track to start")

        try FileManager.default.removeItem(at: tracks[0].url)
        harness.library.refreshAvailability()
        harness.library.selection = []
        #expect(!harness.model.canPlayPause, "the only file is gone and nothing is selected")
    }

    @Test func canPlayPauseIsTrueForASelectedRowEvenIfItsFileIsGone() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        try FileManager.default.removeItem(at: tracks[0].url)
        harness.library.refreshAvailability()
        harness.library.selection = [tracks[0].id]

        // Playing it says why it cannot be played, which is more than a button that does nothing.
        #expect(harness.model.canPlayPause)
    }

    @Test func canPlayPauseIsTrueWhileATrackIsLoadedAndFalseWhileRecording() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        harness.model.play(tracks[0])
        #expect(harness.model.canPlayPause)

        await harness.model.toggleRecording()

        #expect(!harness.model.canPlayPause)
    }

    @Test func playPauseWhilePlayingPauses() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.model.play(tracks[0])

        harness.model.playPause()
        #expect(harness.player.status == .paused)
        #expect(harness.model.nowPlayingID == tracks[0].id)

        harness.model.playPause()
        #expect(harness.player.status == .playing)
    }

    // MARK: A file that cannot be played

    @Test func playingMissingFileShowsMessage() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        try FileManager.default.removeItem(at: tracks[0].url)
        harness.playback.failingURLs = [tracks[0].url]
        #expect(harness.library.tracks[0].isMissing == false, "the list has not looked yet")

        harness.model.play(tracks[0])

        #expect(harness.player.errorMessage == "Couldn't play \(tracks[0].displayName).")
        #expect(harness.model.nowPlayingID == nil)
        #expect(harness.library.tracks[0].isMissing, "the row should now be dimmed")
        #expect(!harness.library.tracks[1].isMissing)
    }

    @Test func aFileThatCannotBePlayedButIsThereIsNotCalledMissing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        harness.playback.failingURLs = [tracks[0].url]

        harness.model.play(tracks[0])

        #expect(harness.player.errorMessage == "Couldn't play \(tracks[0].displayName).")
        #expect(!harness.library.tracks[0].isMissing)
    }

    @Test func aFileThatCannotBePlayedStopsWhatWasPlaying() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.playback.failingURLs = [tracks[1].url]
        harness.model.play(tracks[0])

        harness.model.play(tracks[1])

        #expect(harness.player.status == .idle)
        #expect(harness.model.nowPlayingID == nil)
    }
}
