import AVFoundation
import Foundation

@testable import RecorderFeature

/// A time limit that the test holds, in place of the engine's real ten seconds.
///
/// Each time the engine starts to wait on it, the limit makes a `Call`. The test gets it with `nextCall()`, which
/// returns once the engine is waiting, and lets the time run out with `timeRunsOut()`. Like the engine's `Task.sleep`,
/// a call that is cancelled returns at once, and it says which it was: that is how a test sees that the engine let a
/// limit go when the callback came first, so that nothing is left waiting.
final class GatedLimit {
    final class Call {
        private let timeIsUp = AsyncStream.makeStream(of: Void.self)
        /// Sent when the limit returns: `true` if the engine cancelled it, `false` if the time ran out.
        let returned = Signal<Bool>()

        fileprivate func wait() async {
            for await _ in timeIsUp.stream { break }
            returned.send(Task.isCancelled)
        }

        /// The time is up.
        func timeRunsOut() {
            timeIsUp.continuation.yield(())
        }
    }

    /// The calls the engine has made that the test has not asked for yet.
    private var unclaimed: [Call] = []
    private var claimant: CheckedContinuation<Call, Never>?

    /// What the engine is given as the limit.
    var limit: @MainActor () async -> Void {
        { [self] in
            let call = Call()
            if let claimant {
                self.claimant = nil
                claimant.resume(returning: call)
            } else {
                unclaimed.append(call)
            }
            await call.wait()
        }
    }

    /// The next time the engine waits on the limit, once it does.
    func nextCall() async -> Call {
        if !unclaimed.isEmpty {
            return unclaimed.removeFirst()
        }
        return await withCheckedContinuation { claimant = $0 }
    }
}

/// What the engine was told about a recording that ended by itself.
final class InterruptionLog {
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

/// What the engine reads from the file output when the start limit runs out, in the test's hands.
final class DataReading {
    /// Whether the file output has written data.
    var hasWrittenData: Bool
    /// How many times the engine has looked.
    private(set) var reads = 0

    init(hasWrittenData: Bool) {
        self.hasWrittenData = hasWrittenData
    }

    func read() -> Bool {
        reads += 1
        return hasWrittenData
    }
}

/// A live engine whose limits and readings the test holds, so that no test waits for time to pass.
///
/// Recordings are given to the engine with `record()` and reported to by hand through their event streams. None is
/// ever opened: no microphone is chosen, no input is added to a session and no session is started, so nothing is
/// captured and nothing asks for access.
final class EngineRig {
    let engine: CaptureRecordingEngine
    /// The time the engine waits for a recording to begin.
    let start: GatedLimit
    /// The time it waits for the file to close.
    let finish: GatedLimit
    /// What it reads from the file output when the start limit is up.
    let reading: DataReading
    let interruptions: InterruptionLog

    init(hasWrittenData: Bool = false) {
        let start = GatedLimit()
        let finish = GatedLimit()
        let reading = DataReading(hasWrittenData: hasWrittenData)
        let engine = CaptureRecordingEngine(
            limits: CaptureLimits(
                start: start.limit,
                finish: finish.limit,
                hasWrittenData: { _ in reading.read() },
            )
        )
        self.start = start
        self.finish = finish
        self.reading = reading
        self.engine = engine
        interruptions = InterruptionLog(on: engine)
    }

    /// A recording the engine follows, as it is just after `startRecording` was called.
    func record() -> ActiveRecording {
        let active = ActiveRecording()
        engine.adopt(active)
        return active
    }

    /// Has the engine start the recording and the file output report that data is flowing.
    func startedRecording() async -> ActiveRecording {
        let active = record()
        active.events.yield(.started)
        _ = await active.progress.began.wait()
        return active
    }
}
