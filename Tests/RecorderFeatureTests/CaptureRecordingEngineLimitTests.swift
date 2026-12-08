import Foundation
import Testing

@testable import RecorderFeature

/// What the live engine does when the file output does not report in time. No wait on one of its callbacks is
/// unbounded: a callback that never comes cannot hold the engine, and with it the model and the quit of the app, for
/// good.
///
/// The limits are held by the test (`EngineRig`), so no test waits for time to pass, and no recording is ever opened:
/// nothing is captured and nothing asks for access. These tests do not call `start` or `requestPermission`; a start
/// is tried from where it waits for the first data, with `finishStarting`, inside the line `start` waits in.
struct CaptureRecordingEngineLimitTests {
    // MARK: A stop whose file never closes

    @Test(.timeLimit(.minutes(1)))
    func aStopWhoseFileNeverClosesGivesUpAndSaysTheFileWasNotSaved() async throws {
        let rig = EngineRig()
        let active = await rig.startedRecording()

        let stopping = Task { try await rig.engine.stop() }
        let limit = await rig.finish.nextCall()
        limit.timeRunsOut()

        await #expect(throws: RecordingError.couldNotSave) {
            try await stopping.value
        }
        #expect(rig.engine.current == nil)
        #expect(active.progress.phase == .ended)
        #expect(rig.interruptions.reported.isEmpty)
    }

    /// The line `start` and `stop` wait in is free after a give-up: the next recording starts and stops as usual.
    @Test(.timeLimit(.minutes(1)))
    func aStopThatGaveUpDoesNotBlockTheNextStartAndStop() async throws {
        let rig = EngineRig()
        _ = await rig.startedRecording()
        let stopping = Task { try await rig.engine.stop() }
        await rig.finish.nextCall().timeRunsOut()
        await #expect(throws: RecordingError.couldNotSave) {
            try await stopping.value
        }

        let second = rig.record()
        let starting = Task {
            try await rig.engine.operations.run { try await rig.engine.finishStarting(second) }
        }
        second.events.yield(.started)
        try await starting.value
        let stoppingSecond = Task { try await rig.engine.stop() }
        _ = await rig.finish.nextCall()
        second.events.yield(.finished(nil))
        try await stoppingSecond.value

        #expect(rig.engine.current == nil)
        #expect(rig.interruptions.reported.isEmpty)
    }

    // MARK: A start that is given up

    @Test(.timeLimit(.minutes(1)))
    func aStartThatIsGivenUpAndWhoseFileNeverClosesSaysItCouldNotStart() async throws {
        let rig = EngineRig()
        let active = rig.record()

        let starting = Task {
            try await rig.engine.operations.run { try await rig.engine.finishStarting(active) }
        }
        await rig.start.nextCall().timeRunsOut()
        await rig.finish.nextCall().timeRunsOut()

        await #expect(throws: RecordingError.couldNotStart) {
            try await starting.value
        }
        #expect(rig.engine.current == nil)
        #expect(rig.reading.reads == 1)
        // Nothing is held: a stop has nothing to stop, and the line is free.
        try await rig.engine.stop()
        await rig.engine.operations.run {}
    }

    /// Giving up asks the file output to stop and waits for it to close the file, which it usually does.
    @Test(.timeLimit(.minutes(1)))
    func aStartThatIsGivenUpWaitsForTheFileToCloseAndLetsTheLimitGo() async throws {
        let rig = EngineRig()
        let active = rig.record()

        let starting = Task {
            try await rig.engine.operations.run { try await rig.engine.finishStarting(active) }
        }
        await rig.start.nextCall().timeRunsOut()
        let finishLimit = await rig.finish.nextCall()
        active.events.yield(.finished(nil))

        await #expect(throws: RecordingError.couldNotStart) {
            try await starting.value
        }
        #expect(await finishLimit.returned.wait() == true)
        #expect(rig.engine.current == nil)
    }

    // MARK: A callback that comes after the engine gave up

    /// The callback that was lost turns up in the end. It is ignored: no crash, no second answer to whoever waited,
    /// nothing told to the model, and the next recording does not feel it.
    @Test(.timeLimit(.minutes(1)))
    func aFinishThatComesAfterTheEngineGaveUpChangesNothing() async throws {
        let rig = EngineRig()
        let active = await rig.startedRecording()
        let stopping = Task { try await rig.engine.stop() }
        await rig.finish.nextCall().timeRunsOut()
        await #expect(throws: RecordingError.couldNotSave) {
            try await stopping.value
        }

        active.events.yield(.finished(.interrupted))
        rig.engine.deliver(.finished(.interrupted), to: active)
        rig.engine.deliver(.started, to: active)
        await rig.engine.operations.run {}

        #expect(rig.interruptions.reported.isEmpty)
        #expect(rig.engine.current == nil)
        #expect(active.progress.phase == .ended)
        #expect(await active.progress.ended.wait() == .couldNotSave)

        let second = await rig.startedRecording()
        let stoppingSecond = Task { try await rig.engine.stop() }
        _ = await rig.finish.nextCall()
        active.events.yield(.finished(.interrupted))
        rig.engine.deliver(.finished(.interrupted), to: active)
        second.events.yield(.finished(nil))
        try await stoppingSecond.value

        #expect(rig.interruptions.reported.isEmpty)
        #expect(rig.engine.current == nil)
    }

    // MARK: The normal paths

    /// The callback is first: the stop returns, and the limit that was waiting is let go and not left to run out.
    @Test(.timeLimit(.minutes(1)))
    func aStopWhoseFileClosesInTimeReturnsAndLetsTheLimitGo() async throws {
        let rig = EngineRig()
        let active = await rig.startedRecording()

        let stopping = Task { try await rig.engine.stop() }
        let limit = await rig.finish.nextCall()
        active.events.yield(.finished(nil))
        try await stopping.value

        #expect(await limit.returned.wait() == true)
        #expect(rig.engine.current == nil)
        #expect(rig.interruptions.reported.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func aStopThatFindsAProblemWithTheFileStillSaysSo() async throws {
        let rig = EngineRig()
        let active = await rig.startedRecording()

        let stopping = Task { try await rig.engine.stop() }
        _ = await rig.finish.nextCall()
        active.events.yield(.finished(.interrupted))

        await #expect(throws: RecordingError.interrupted) {
            try await stopping.value
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func aStartWhoseFirstDataComesInTimeReturnsAndLetsTheLimitGo() async throws {
        let rig = EngineRig()
        let active = rig.record()

        let starting = Task {
            try await rig.engine.operations.run { try await rig.engine.finishStarting(active) }
        }
        let limit = await rig.start.nextCall()
        active.events.yield(.started)
        try await starting.value

        #expect(await limit.returned.wait() == true)
        #expect(rig.engine.current === active)
        #expect(active.progress.phase == .recording)
        #expect(rig.reading.reads == 0)
    }

    // MARK: A start that does not hear the first-data callback

    /// Nobody can check without a microphone that the file output calls the first-data callback. A recording that has
    /// written data is recording, whether or not it said so, and the start must not fail it.
    @Test(.timeLimit(.minutes(1)))
    func aStartWhoseCallbackNeverComesCountsAsStartedWhenDataWasWritten() async throws {
        let rig = EngineRig(hasWrittenData: true)
        let active = rig.record()

        let starting = Task {
            try await rig.engine.operations.run { try await rig.engine.finishStarting(active) }
        }
        let limit = await rig.start.nextCall()
        #expect(rig.reading.reads == 0)
        limit.timeRunsOut()
        try await starting.value

        #expect(rig.reading.reads == 1)
        #expect(rig.engine.current === active)
        #expect(active.progress.phase == .recording)
        // The callback that was missing may still come, and changes nothing.
        active.events.yield(.started)
        await rig.engine.operations.run {}
        #expect(active.progress.phase == .recording)

        // The recording goes on, and stops as any other does.
        let stopping = Task { try await rig.engine.stop() }
        _ = await rig.finish.nextCall()
        active.events.yield(.finished(nil))
        try await stopping.value
        #expect(rig.engine.current == nil)
        #expect(rig.interruptions.reported.isEmpty)
    }

    /// With no data written the start is given up, as when the limit had only the callback to go on.
    @Test(.timeLimit(.minutes(1)))
    func aStartWhoseCallbackNeverComesAndNothingWasWrittenIsGivenUp() async throws {
        let rig = EngineRig(hasWrittenData: false)
        let active = rig.record()

        let starting = Task {
            try await rig.engine.operations.run { try await rig.engine.finishStarting(active) }
        }
        await rig.start.nextCall().timeRunsOut()
        let finishLimit = await rig.finish.nextCall()
        #expect(active.progress.phase == .stopping)
        active.events.yield(.finished(nil))

        await #expect(throws: RecordingError.couldNotStart) {
            try await starting.value
        }
        #expect(await finishLimit.returned.wait() == true)
        #expect(rig.reading.reads == 1)
        #expect(rig.engine.current == nil)
    }

    // MARK: What the engine is given by default

    /// A file output that never recorded has written nothing.
    @Test func theRealReadingSaysNothingWasWrittenByAFileOutputThatNeverRecorded() {
        #expect(CaptureLimits.standard.hasWrittenData(ActiveRecording().output) == false)
    }

    @Test func eachWaitOnACaptureCallbackIsTenSecondsByDefault() {
        #expect(CaptureLimits.startWait == .seconds(10))
        #expect(CaptureLimits.finishWait == .seconds(10))
    }
}
