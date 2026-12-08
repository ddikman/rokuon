import Foundation
import Testing

@testable import RecorderFeature

/// What the model does when things happen while it is half way through something, and with files that are empty or
/// missing. The scripted engine holds a call where the test says, so no test waits for time to pass.
struct RecorderModelOrderingTests {
    private static let interruptedMessage = "Recording stopped because the microphone was disconnected."

    @Test(.timeLimit(.minutes(1)))
    func aSecondStartWhileThePromptIsUpDoesNothing() async throws {
        let engine = ScriptedEngine()
        engine.permission = .undetermined
        engine.permissionRequest.isGated = true
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        let first = Task { await harness.model.start() }
        await engine.permissionRequest.waitUntilReached()

        // The person presses Record again while the system's microphone prompt is still on screen.
        await harness.model.start()

        #expect(engine.permissionRequest.passes == 1)
        engine.permissionRequest.release()
        await first.value
        #expect(harness.model.status == .recording)
        #expect(engine.starts.count == 1)
        #expect(harness.willStartCalls == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func stopWhileStartingWaitsForTheStartThenStops() async throws {
        let engine = ScriptedEngine()
        engine.startCall.isGated = true
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        let starting = Task { await harness.model.start() }
        await engine.startCall.waitUntilReached()
        #expect(harness.model.status == .starting)

        // The app is quitting just as the recording starts: the stop must not be lost.
        let stopping = Task { await harness.model.stop() }
        await Task.yield()
        engine.startCall.release()
        await starting.value
        await stopping.value

        #expect(harness.model.status == .idle)
        #expect(engine.stops == 1)
        #expect(harness.finished.count == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func aSecondStopWaitsForTheFirstToFinishTheFile() async throws {
        let engine = ScriptedEngine()
        engine.stopCall.isGated = true
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()
        let first = Task { await harness.model.stop() }
        await engine.stopCall.waitUntilReached()

        // Quitting while the stop is still finishing the file must wait for the file, not leave it half written.
        let second = Task {
            await harness.model.stop()
            return harness.model.status
        }
        await Task.yield()
        engine.stopCall.release()
        await first.value
        let statusWhenTheSecondReturned = await second.value

        #expect(statusWhenTheSecondReturned == .idle)
        #expect(engine.stops == 1)
        #expect(harness.finished.count == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func aCaptureThatEndsWhileStoppingIsReportedOnce() async throws {
        let engine = ScriptedEngine()
        engine.stopCall.isGated = true
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()
        let stopping = Task { await harness.model.stop() }
        await engine.stopCall.waitUntilReached()

        engine.interrupt()
        engine.stopCall.release()
        await stopping.value

        #expect(harness.finished.count == 1)
        #expect(harness.model.errorMessage == nil)
        #expect(harness.model.status == .idle)
    }

    @Test(.timeLimit(.minutes(1)))
    func aCaptureThatEndsWhileStartingEndsTheStart() async throws {
        let engine = ScriptedEngine()
        engine.startCall.isGated = true
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        let starting = Task { await harness.model.start() }
        await engine.startCall.waitUntilReached()

        // The microphone is unplugged before the engine has finished starting. It had written its file.
        engine.interrupt()
        engine.startCall.release()
        await starting.value

        #expect(harness.model.status == .idle)
        #expect(harness.model.errorMessage == Self.interruptedMessage)
        #expect(harness.finished.count == 1)
        #expect(!harness.ticker.isRunning)
        #expect(harness.model.currentFileName == nil)
    }

    // MARK: Files

    @Test func aFailedStartRemovesTheEmptyFileTheEngineLeftBehind() async throws {
        let engine = ScriptedEngine()
        engine.bytesWrittenOnStart = 0
        engine.startError = .couldNotStart
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        await harness.model.start()

        let url = try #require(engine.starts.last?.url)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(harness.model.errorMessage == "Couldn't start recording.")
        #expect(harness.finished.isEmpty)
    }

    /// Only an empty file is the recorder's to remove. A start that failed after its file got audio, as when the engine
    /// gave it up late, keeps the file, shows the message, and tells the app about the file once, like any other
    /// recording that ended with something wrong.
    @Test func startFailureStillReportsAFileWithAudio() async throws {
        let engine = ScriptedEngine()
        engine.bytesWrittenOnStart = 16
        engine.startError = .couldNotStart
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        await harness.model.start()

        let url = try #require(engine.starts.last?.url)
        #expect(try Data(contentsOf: url).count == 16)
        #expect(harness.finished == [url])
        #expect(harness.model.errorMessage == "Couldn't start recording.")
        #expect(harness.model.status == .idle)
        #expect(harness.model.currentFileName == nil)
        #expect(!harness.ticker.isRunning)
    }

    /// A start that failed with no file at all has nothing to report and nothing to remove.
    @Test func startFailureWithNoFileReportsNothing() async throws {
        let engine = ScriptedEngine()
        engine.bytesWrittenOnStart = nil
        engine.startError = .couldNotStart
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        await harness.model.start()

        #expect(harness.finished.isEmpty)
        #expect(harness.model.errorMessage == "Couldn't start recording.")
        #expect(harness.model.status == .idle)
    }

    @Test func aRecordingThatLeftNothingIsNotReportedAndNothingIsLeftBehind() async throws {
        let engine = ScriptedEngine()
        engine.bytesWrittenOnStart = 0
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()

        await harness.model.stop()

        let url = try #require(engine.starts.last?.url)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(harness.finished.isEmpty)
        #expect(harness.model.errorMessage == "Couldn't save the recording.")
        #expect(harness.model.status == .idle)
    }

    @Test func aRecordingWhoseFileNeverAppearedIsNotReported() async throws {
        let engine = ScriptedEngine()
        engine.bytesWrittenOnStart = nil
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()

        await harness.model.stop()

        #expect(harness.finished.isEmpty)
        #expect(harness.model.errorMessage == "Couldn't save the recording.")
    }

    /// An interruption has its own message, and an empty file is not reported even then.
    @Test func anInterruptionThatLeftNothingKeepsItsOwnMessage() async throws {
        let engine = ScriptedEngine()
        engine.bytesWrittenOnStart = 0
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()

        engine.interrupt()

        #expect(harness.finished.isEmpty)
        #expect(harness.model.errorMessage == Self.interruptedMessage)
    }
}
