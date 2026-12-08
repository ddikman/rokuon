import Foundation
import Testing

@testable import RecorderFeature

/// What the live engine does with what the file output reports, tried on the real engine class.
///
/// Each recording here is given to the engine with `adopt` and reported to by hand through its event stream. It is
/// never opened: no microphone is chosen, no input is added to its session and the session is never started, so
/// nothing is captured and nothing asks for access. These tests do not call `start` or `requestPermission`.
struct CaptureRecordingEngineFlowTests {
    /// What the engine told the model about a recording that ended by itself.
    private final class Interruptions {
        private(set) var reported: [RecordingError] = []
        /// Sent with the first report.
        let first = Signal<RecordingError>()

        init(on engine: CaptureRecordingEngine) {
            engine.onInterruption = { [self] error in
                reported.append(error)
                first.send(error)
            }
        }
    }

    // MARK: Ending by itself

    @Test(.timeLimit(.minutes(1)))
    func anEndNobodyAskedForIsReportedOnceAndTheRecordingIsCleared() async {
        let engine = CaptureRecordingEngine()
        let interruptions = Interruptions(on: engine)
        let active = ActiveRecording()
        engine.adopt(active)

        active.events.yield(.started)
        active.events.yield(.finished(nil))
        let error = await interruptions.first.wait()

        #expect(error == .interrupted)
        #expect(interruptions.reported == [.interrupted])
        #expect(engine.current == nil)
        #expect(engine.level == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func aProblemWithTheFileIsWhatTheModelIsTold() async {
        let engine = CaptureRecordingEngine()
        let interruptions = Interruptions(on: engine)
        let active = ActiveRecording()
        engine.adopt(active)

        active.events.yield(.started)
        active.events.yield(.finished(.couldNotSave))

        #expect(await interruptions.first.wait() == .couldNotSave)
    }

    /// The first report is not lost, and a repeated one is not told again.
    @Test(.timeLimit(.minutes(1)))
    func aRepeatedFinishIsNotReportedAgain() async {
        let engine = CaptureRecordingEngine()
        let interruptions = Interruptions(on: engine)
        let active = ActiveRecording()
        engine.adopt(active)
        active.events.yield(.started)
        active.events.yield(.finished(nil))
        _ = await interruptions.first.wait()

        active.events.yield(.finished(.couldNotSave))
        await engine.operations.run {}

        #expect(interruptions.reported == [.interrupted])
    }

    // MARK: Stopping

    @Test(.timeLimit(.minutes(1)))
    func stopWaitsForTheFileToCloseAndThenClearsTheRecording() async throws {
        let engine = CaptureRecordingEngine()
        let interruptions = Interruptions(on: engine)
        let active = ActiveRecording()
        engine.adopt(active)
        active.events.yield(.started)
        while active.progress.phase != .recording { await Task.yield() }

        let stopping = Task { try await engine.stop() }
        while active.progress.phase != .stopping { await Task.yield() }
        // The file is not closed yet, so the stop has not returned and the recording is still there.
        #expect(engine.current === active)
        active.events.yield(.finished(nil))
        try await stopping.value

        #expect(engine.current == nil)
        #expect(interruptions.reported.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func stopTellsWhatWentWrongWithTheFile() async {
        let engine = CaptureRecordingEngine()
        let active = ActiveRecording()
        engine.adopt(active)
        active.events.yield(.started)
        while active.progress.phase != .recording { await Task.yield() }

        let stopping = Task { try await engine.stop() }
        while active.progress.phase != .stopping { await Task.yield() }
        active.events.yield(.finished(.couldNotSave))

        await #expect(throws: RecordingError.couldNotSave) {
            try await stopping.value
        }
        #expect(engine.current == nil)
    }

    /// Once the report has been made the recording is gone, and stopping what is not there does nothing.
    @Test(.timeLimit(.minutes(1)))
    func stopAfterTheReportDoesNothing() async throws {
        let engine = CaptureRecordingEngine()
        let interruptions = Interruptions(on: engine)
        let active = ActiveRecording()
        engine.adopt(active)
        active.events.yield(.started)
        active.events.yield(.finished(nil))
        _ = await interruptions.first.wait()

        try await engine.stop()
        try await engine.stop()

        #expect(interruptions.reported == [.interrupted])
        #expect(engine.current == nil)
    }

    // MARK: A stop and an end that meet

    /// The recording ends by itself while the line is busy, and a stop is asked for before the engine's own report
    /// gets its turn. The stop tells the problem, and the report that comes after finds nothing left to tell.
    @Test(.timeLimit(.minutes(1)))
    func aStopThatIsFirstInLineTakesTheReportFromTheCallback() async {
        let engine = CaptureRecordingEngine()
        let interruptions = Interruptions(on: engine)
        let active = ActiveRecording()
        engine.adopt(active)
        let busy = Checkpoint()
        busy.isGated = true
        let holder = Task { await engine.operations.run { await busy.pass() } }
        await busy.waitUntilReached()

        let stopping = Task { try await engine.stop() }
        while engine.operations.waitingCount < 1 { await Task.yield() }
        active.events.yield(.started)
        active.events.yield(.finished(nil))
        while engine.operations.waitingCount < 2 { await Task.yield() }
        busy.release()
        await holder.value

        await #expect(throws: RecordingError.interrupted) {
            try await stopping.value
        }
        // Whatever was queued behind the stop has run when this returns.
        await engine.operations.run {}
        #expect(interruptions.reported.isEmpty)
        #expect(engine.current == nil)
    }

    /// The other way round: the engine's report is first in line, and the stop that follows has nothing to stop.
    @Test(.timeLimit(.minutes(1)))
    func aReportThatIsFirstInLineLeavesTheStopNothingToDo() async throws {
        let engine = CaptureRecordingEngine()
        let interruptions = Interruptions(on: engine)
        let active = ActiveRecording()
        engine.adopt(active)
        let busy = Checkpoint()
        busy.isGated = true
        let holder = Task { await engine.operations.run { await busy.pass() } }
        await busy.waitUntilReached()
        active.events.yield(.started)
        active.events.yield(.finished(nil))
        while engine.operations.waitingCount < 1 { await Task.yield() }

        let stopping = Task { try await engine.stop() }
        while engine.operations.waitingCount < 2 { await Task.yield() }
        busy.release()
        await holder.value
        try await stopping.value

        #expect(interruptions.reported == [.interrupted])
        #expect(engine.current == nil)
    }
}
