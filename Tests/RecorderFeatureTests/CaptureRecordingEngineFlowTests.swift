import Foundation
import Testing

@testable import RecorderFeature

/// What the live engine does with what the file output reports, tried on the real engine class.
///
/// Each recording here is given to the engine with `adopt` and reported to by hand through its event stream. It is
/// never opened: no microphone is chosen, no input is added to its session and the session is never started, so
/// nothing is captured and nothing asks for access. These tests do not call `start` or `requestPermission`.
///
/// None of them polls or waits for time to pass. Where a test must know that the engine has got to a point, it waits
/// at that point: for the report that data is flowing, for the engine to begin waiting on the file to close
/// (`EngineRig`'s limits), or for calls to stand in the line (`SerialOperations.waitUntilQueued`).
struct CaptureRecordingEngineFlowTests {
    // MARK: Ending by itself

    @Test(.timeLimit(.minutes(1)))
    func anEndNobodyAskedForIsReportedOnceAndTheRecordingIsCleared() async {
        let rig = EngineRig()
        let active = rig.record()

        active.events.yield(.started)
        active.events.yield(.finished(nil))
        let error = await rig.interruptions.first.wait()

        #expect(error == .interrupted)
        #expect(rig.interruptions.reported == [.interrupted])
        #expect(rig.engine.current == nil)
        #expect(rig.engine.level == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func aProblemWithTheFileIsWhatTheModelIsTold() async {
        let rig = EngineRig()
        let active = rig.record()

        active.events.yield(.started)
        active.events.yield(.finished(.couldNotSave))

        #expect(await rig.interruptions.first.wait() == .couldNotSave)
    }

    /// The first report is not lost, and a repeated one is not told again.
    @Test(.timeLimit(.minutes(1)))
    func aRepeatedFinishIsNotReportedAgain() async {
        let rig = EngineRig()
        let active = rig.record()
        active.events.yield(.started)
        active.events.yield(.finished(nil))
        _ = await rig.interruptions.first.wait()

        active.events.yield(.finished(.couldNotSave))
        await rig.engine.operations.run {}

        #expect(rig.interruptions.reported == [.interrupted])
    }

    // MARK: Stopping

    @Test(.timeLimit(.minutes(1)))
    func stopWaitsForTheFileToCloseAndThenClearsTheRecording() async throws {
        let rig = EngineRig()
        let active = await rig.startedRecording()

        let stopping = Task { try await rig.engine.stop() }
        // The engine has asked the file output to stop, and now waits for the report that the file is closed.
        _ = await rig.finish.nextCall()
        #expect(active.progress.phase == .stopping)
        // The file is not closed yet, so the stop has not returned and the recording is still there.
        #expect(rig.engine.current === active)
        active.events.yield(.finished(nil))
        try await stopping.value

        #expect(rig.engine.current == nil)
        #expect(rig.interruptions.reported.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func stopTellsWhatWentWrongWithTheFile() async {
        let rig = EngineRig()
        let active = await rig.startedRecording()

        let stopping = Task { try await rig.engine.stop() }
        _ = await rig.finish.nextCall()
        active.events.yield(.finished(.couldNotSave))

        await #expect(throws: RecordingError.couldNotSave) {
            try await stopping.value
        }
        #expect(rig.engine.current == nil)
    }

    /// Once the report has been made the recording is gone, and stopping what is not there does nothing.
    @Test(.timeLimit(.minutes(1)))
    func stopAfterTheReportDoesNothing() async throws {
        let rig = EngineRig()
        let active = rig.record()
        active.events.yield(.started)
        active.events.yield(.finished(nil))
        _ = await rig.interruptions.first.wait()

        try await rig.engine.stop()
        try await rig.engine.stop()

        #expect(rig.interruptions.reported == [.interrupted])
        #expect(rig.engine.current == nil)
    }

    // MARK: A stop and an end that meet

    /// The recording ends by itself while the line is busy, and a stop is asked for before the engine's own report
    /// gets its turn. The stop tells the problem, and the report that comes after finds nothing left to tell.
    @Test(.timeLimit(.minutes(1)))
    func aStopThatIsFirstInLineTakesTheReportFromTheCallback() async {
        let rig = EngineRig()
        let active = rig.record()
        let busy = Checkpoint()
        busy.isGated = true
        let holder = Task { await rig.engine.operations.run { await busy.pass() } }
        await busy.waitUntilReached()

        let stopping = Task { try await rig.engine.stop() }
        await rig.engine.operations.waitUntilQueued(1)
        active.events.yield(.started)
        active.events.yield(.finished(nil))
        await rig.engine.operations.waitUntilQueued(2)
        busy.release()
        await holder.value

        await #expect(throws: RecordingError.interrupted) {
            try await stopping.value
        }
        // Whatever was queued behind the stop has run when this returns.
        await rig.engine.operations.run {}
        #expect(rig.interruptions.reported.isEmpty)
        #expect(rig.engine.current == nil)
    }

    /// The other way round: the engine's report is first in line, and the stop that follows has nothing to stop.
    @Test(.timeLimit(.minutes(1)))
    func aReportThatIsFirstInLineLeavesTheStopNothingToDo() async throws {
        let rig = EngineRig()
        let active = rig.record()
        let busy = Checkpoint()
        busy.isGated = true
        let holder = Task { await rig.engine.operations.run { await busy.pass() } }
        await busy.waitUntilReached()
        active.events.yield(.started)
        active.events.yield(.finished(nil))
        await rig.engine.operations.waitUntilQueued(1)

        let stopping = Task { try await rig.engine.stop() }
        await rig.engine.operations.waitUntilQueued(2)
        busy.release()
        await holder.value
        try await stopping.value

        #expect(rig.interruptions.reported == [.interrupted])
        #expect(rig.engine.current == nil)
    }
}
