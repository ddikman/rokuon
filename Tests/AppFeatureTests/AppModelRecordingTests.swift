import Foundation
import LibraryFeature
import PlayerFeature
import RecorderFeature
import Testing

@testable import AppFeature

/// What recording does to the rest of the app: it pauses playback and keeps it from starting, and what it records
/// ends up in the list, selected and not playing. The engine is a fake, so no microphone is opened.
@Suite(.timeLimit(.minutes(1)))
struct AppModelRecordingTests {
    @Test func recordingPausesPlaybackAndAddsTheFile() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.model.play(tracks[0])

        await harness.model.toggleRecording()

        #expect(harness.player.status == .paused)
        #expect(harness.recorder.status == .recording)
        #expect(harness.model.nowPlayingID == tracks[0].id, "the track is paused, not dropped")

        await harness.model.toggleRecording()

        #expect(harness.recorder.status == .idle)
        #expect(harness.library.tracks.count == 3)
        let recorded = try #require(harness.library.tracks.last)
        #expect(recorded.displayName.hasPrefix("Recording "))
        #expect(recorded.displayName.hasSuffix(".wav"))
        #expect(harness.library.selection == [recorded.id], "the recording is the only selected row")
        #expect(harness.library.scrollTarget == recorded.id)
        #expect(harness.player.status == .paused, "recording ends without resuming playback")
        #expect(harness.model.nowPlayingID == tracks[0].id, "and without playing the recording")
        #expect(harness.playback.loadedURL == tracks[0].url)
    }

    @Test func aRecordingIsAddedWhenNothingWasPlaying() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }

        await harness.model.toggleRecording()
        await harness.model.toggleRecording()

        #expect(harness.library.tracks.count == 1)
        let recorded = try #require(harness.library.tracks.first)
        #expect(harness.library.selection == [recorded.id])
        #expect(harness.player.status == .idle, "a recording does not auto-play")
        #expect(harness.model.nowPlayingID == nil)
    }

    @Test func aRecordingIsAddedAfterTheSavedList() async throws {
        let harness = try AppHarness(saved: ["a"])
        defer { harness.tearDown() }

        // A recording made before the saved list has been read joins it rather than replacing it.
        await harness.model.toggleRecording()
        await harness.model.toggleRecording()

        #expect(harness.library.tracks.count == 2)
        #expect(harness.library.tracks.first?.displayName == "a.wav")
        #expect(harness.library.tracks.last?.displayName.hasPrefix("Recording ") == true)
    }

    @Test func startingARecordingWithPlaybackIdleStartsNothingElse() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        _ = try await harness.addTracks(["a"])

        await harness.model.toggleRecording()

        #expect(harness.player.status == .idle)
        #expect(harness.playback.loadedURL == nil)
        #expect(harness.recorder.status == .recording)
    }

    @Test func playbackControlsAreInertWhileRecording() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.model.play(tracks[1])
        #expect(harness.model.canControlPlayback)

        await harness.model.toggleRecording()

        #expect(!harness.model.canControlPlayback)
        harness.model.playPause()
        harness.model.next()
        harness.model.previous()
        harness.model.play(tracks[2])
        #expect(harness.player.status == .paused)
        #expect(harness.model.nowPlayingID == tracks[1].id)
        #expect(harness.playback.loadedURL == tracks[1].url)
        #expect(harness.player.errorMessage == nil)
    }

    @Test func playPauseWhileRecordingDoesNotStartTheListFromIdle() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        _ = try await harness.addTracks(["a", "b"])
        await harness.model.toggleRecording()

        // Playing now would put the track on the recording.
        harness.model.playPause()

        #expect(harness.player.status == .idle)
        #expect(harness.playback.loadedURL == nil)
    }

    @Test func playbackControlsComeBackWhenTheRecordingEnds() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        harness.model.play(tracks[0])
        await harness.model.toggleRecording()
        await harness.model.toggleRecording()
        #expect(harness.model.canControlPlayback)

        harness.model.playPause()

        #expect(harness.player.status == .playing, "the paused track resumes when asked to")
        #expect(harness.model.nowPlayingID == tracks[0].id)
    }

    @Test func canControlPlaybackFollowsTheRecorderThroughItsPhases() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        #expect(harness.model.canControlPlayback)

        await harness.model.toggleRecording()
        #expect(harness.recorder.status == .recording)
        #expect(!harness.model.canControlPlayback)

        await harness.model.toggleRecording()
        #expect(harness.recorder.status == .idle)
        #expect(harness.model.canControlPlayback)
    }

    @Test func interruptedRecordingIsStillAdded() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        _ = try await harness.addTracks(["a"])
        await harness.model.toggleRecording()
        #expect(harness.recorder.status == .recording)

        harness.capture.simulateInterruption()
        await harness.model.waitForPendingWork()

        #expect(harness.recorder.status == .idle)
        #expect(harness.recorder.errorMessage != nil, "the recorder says what happened")
        #expect(harness.library.tracks.count == 2, "the partial file is appended")
        let partial = try #require(harness.library.tracks.last)
        #expect(partial.displayName.hasPrefix("Recording "))
        #expect(harness.library.selection == [partial.id])
        #expect(harness.model.canControlPlayback)
    }

    @Test func aRecordingThatCouldNotStartAddsNothing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        harness.capture.startError = .couldNotStart

        await harness.model.toggleRecording()
        await harness.model.waitForPendingWork()

        #expect(harness.recorder.status == .idle)
        #expect(harness.recorder.errorMessage != nil)
        #expect(harness.library.tracks.isEmpty)
        #expect(harness.model.canControlPlayback)
    }

    @Test func aRecordingThatCouldNotStartLeavesPlaybackPaused() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        harness.model.play(tracks[0])
        harness.capture.startError = .couldNotStart

        await harness.model.toggleRecording()

        // The recorder tells the app before it starts, so a start that then fails leaves playback paused. Not resuming
        // is the same rule as after a recording that worked.
        #expect(harness.player.status == .paused)
        #expect(harness.recorder.status == .idle)
    }

    @Test func aDeniedMicrophoneLeavesPlaybackAlone() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        harness.model.play(tracks[0])
        harness.capture.permission = .denied

        await harness.model.toggleRecording()

        #expect(harness.recorder.needsMicrophoneAccess)
        #expect(harness.recorder.status == .idle)
        #expect(harness.player.status == .playing, "nothing was recorded, so nothing was paused")
        #expect(harness.capture.starts.isEmpty)
    }

    @Test func recordingTwoFilesInARowAddsBoth() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }

        await harness.model.toggleRecording()
        await harness.model.toggleRecording()
        await harness.model.toggleRecording()
        await harness.model.toggleRecording()

        #expect(harness.library.tracks.count == 2)
        #expect(Set(harness.library.tracks.map(\.displayName)).count == 2, "two recordings never share a name")
        let second = try #require(harness.library.tracks.last)
        #expect(harness.library.selection == [second.id])
    }
}
