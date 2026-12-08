import Foundation
import LibraryFeature
import PlayerFeature
import RecorderFeature
import Testing

@testable import AppFeature

/// Quitting: a recording that is running is saved and listed, a conversion that is running is cancelled, and the list is
/// written, all before the app is allowed to go. The list waits a minute before it writes by itself, so anything in the
/// saved list got there because quitting asked for it.
@Suite(.timeLimit(.minutes(1)))
struct AppModelTerminationTests {
    @Test func prepareForTerminationSavesRecordingAndFlushes() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60))
        defer { harness.tearDown() }
        await harness.model.start()
        await harness.model.toggleRecording()
        #expect(harness.recorder.status == .recording)
        #expect(harness.persistence.saveCount == 0)

        await harness.model.prepareForTermination()

        #expect(harness.recorder.status == .idle)
        #expect(!harness.capture.isRecording)
        let started = try #require(harness.capture.starts.first)
        let saved = harness.persistence.saved
        #expect(saved.map(\.displayName) == [started.url.lastPathComponent], "the recording is in the saved list")
        #expect(harness.persistence.saveCount == 1)
        #expect(FileManager.default.fileExists(atPath: started.url.path), "and the file is kept")
    }

    @Test func prepareForTerminationKeepsTheSavedListAroundARecording() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60), saved: ["a", "b"])
        defer { harness.tearDown() }
        await harness.model.start()
        await harness.model.toggleRecording()

        await harness.model.prepareForTermination()

        let names = harness.persistence.saved.map(\.displayName)
        #expect(names.count == 3)
        #expect(Array(names.prefix(2)) == ["a.wav", "b.wav"])
        #expect(names.last?.hasPrefix("Recording ") == true)
    }

    @Test func prepareForTerminationCancelsConversion() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b", "c"])
        harness.conversion.holdsUntilReleased = true
        harness.model.convert(Set(tracks.map(\.id)), to: .flac)
        await harness.conversion.waitForRequests(1)
        #expect(harness.converter.isRunning)

        await harness.model.prepareForTermination()

        #expect(!harness.converter.isRunning)
        #expect(harness.conversion.requests.count <= 1, "the files behind the first were never started")
    }

    @Test func prepareForTerminationWhenIdleJustFlushes() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60))
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        #expect(harness.persistence.saveCount == 0, "the list is still waiting to be written")

        await harness.model.prepareForTermination()

        #expect(harness.persistence.saved.map(\.id) == tracks.map(\.id))
        #expect(harness.persistence.saveCount == 1)
        #expect(harness.recorder.status == .idle)
        #expect(!harness.converter.isRunning)
        #expect(harness.capture.starts.isEmpty, "nothing was started to be stopped")
    }

    @Test func prepareForTerminationBeforeTheListWasReadWritesNothing() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60), saved: ["a"])
        defer { harness.tearDown() }

        // Quitting at the very start must not replace the saved list with the empty one the window starts with.
        await harness.model.prepareForTermination()

        #expect(harness.persistence.saveCount == 0)
        #expect(harness.persistence.saved.map(\.displayName) == ["a.wav"])
    }

    @Test func prepareForTerminationTwiceIsHarmless() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60))
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])

        await harness.model.prepareForTermination()
        await harness.model.prepareForTermination()

        #expect(harness.persistence.saved.map(\.id) == tracks.map(\.id))
        #expect(!harness.converter.isRunning)
        #expect(harness.recorder.status == .idle)
    }

    @Test func nothingNewStartsOnceQuittingBegins() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60))
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a", "b"])
        let more = try harness.makeFiles(["c"])
        await harness.model.prepareForTermination()
        let everyID = Set(tracks.map(\.id))

        // A recording started now would have nobody to stop it, and a list changed now would not be written.
        await harness.model.toggleRecording()
        await harness.model.open(more, playFirst: true)
        harness.model.openInBackground(more, playFirst: true)
        await harness.model.waitForPendingWork()
        harness.model.convert(everyID, to: .wav)
        await harness.converter.waitUntilIdle()

        #expect(harness.capture.starts.isEmpty)
        #expect(harness.recorder.status == .idle)
        #expect(harness.library.tracks.map(\.id) == tracks.map(\.id))
        #expect(harness.player.status == .idle)
        #expect(harness.conversion.requests.isEmpty)
        #expect(harness.model.conversionSources(for: everyID).isEmpty, "the Convert To menu has nothing to convert")
    }

    @Test func aFileAddedBeforeQuittingBeganIsStillWritten() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60))
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a", "b"])
        harness.model.openInBackground(files, playFirst: false)

        // The add is under way when the quit begins. It finishes, and is written.
        await harness.model.prepareForTermination()

        #expect(harness.persistence.saved.map(\.displayName) == ["a.wav", "b.wav"])
    }
}
