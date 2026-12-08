/// Where one recording is between asking the microphone to record and the file being closed, as the file output
/// reports it, and who is to be told.
///
/// The capture engine feeds it what the file output says and acts on the answers. It holds no AVFoundation object, so
/// the decisions it makes can be tried without a microphone.
final class CaptureProgress {
    enum Phase: Equatable {
        /// Recording was asked for and no data has been written yet.
        case starting
        case recording
        /// A stop was asked for, or the start was given up: the file is closing.
        case stopping
        /// The file is closed.
        case ended
    }

    /// What a report that the file is closed means for the engine.
    enum Finish: Equatable {
        /// No data was ever written: the recording did not start.
        case neverStarted
        /// The end that was asked for.
        case stopped
        /// Nobody asked for it: the microphone went away, the disk filled or capture failed. The person is told why.
        case endedByItself(RecordingError)
        /// A report that repeats one already received.
        case ignored
    }

    private(set) var phase = Phase.starting
    /// Sent when the recording has begun (`nil`) or cannot (the problem). The start waits for it.
    let began = Signal<RecordingError?>()
    /// Sent when the file is closed: `nil` when it ended as asked, and otherwise what the person is to be told. A
    /// stop waits for it.
    let ended = Signal<RecordingError?>()
    /// Why the engine itself ended the recording, to tell the person if the file has no problem of its own.
    private var interruption: RecordingError?

    /// Data has begun to be written to the file.
    func started() {
        guard phase == .starting else { return }
        phase = .recording
        began.send(nil)
    }

    /// The file is closed, with `problem` if something went wrong with it.
    func finished(problem: RecordingError?) -> Finish {
        let before = phase
        guard before != .ended else { return .ignored }
        phase = .ended
        switch before {
        case .starting:
            began.send(problem ?? .couldNotStart)
            ended.send(problem)
            return .neverStarted
        case .recording:
            // A problem with the file is worse news than the reason the recording was cut short.
            let error = problem ?? interruption ?? .interrupted
            ended.send(error)
            return .endedByItself(error)
        case .stopping:
            ended.send(problem)
            return .stopped
        case .ended:
            return .ignored
        }
    }

    /// Notes that a stop is being asked for, and says whether the engine should ask the file output to stop. It
    /// should only while recording.
    func requestStop() -> Bool {
        guard phase == .recording else { return false }
        phase = .stopping
        return true
    }

    /// Notes that the engine is ending the recording because the microphone went away or the session failed, and says
    /// whether it should ask the file output to stop. The recording stays `recording`, so that the finish that
    /// follows is told as the recording ending by itself.
    func interrupt(by error: RecordingError) -> Bool {
        guard phase == .recording else { return false }
        interruption = error
        return true
    }

    /// The first data did not come in time. The start has failed, and the engine will stop the file output, so the
    /// finish that follows is a stop and not an interruption.
    func giveUpWaiting() {
        guard phase == .starting else { return }
        phase = .stopping
        began.send(.couldNotStart)
    }

    /// The time to wait for the first-data callback is up. The callback is not the only proof that a recording began:
    /// a file output that has written data is recording, whether or not it said so, so the recording counts as started.
    /// One that has written nothing has failed to begin, and the start is given up.
    func startLimitReached(hasWrittenData: Bool) {
        if hasWrittenData {
            started()
        } else {
            giveUpWaiting()
        }
    }

    /// The time to wait for the file to close is up. The engine takes the session down, which closes the file, and
    /// carries on as if the file had been reported closed with a problem: it could not be saved, as far as anyone who
    /// waited is concerned. The report that was lost, if it ever comes, is ignored.
    func finishLimitReached() {
        guard phase != .ended else { return }
        phase = .ended
        began.send(.couldNotStart)
        ended.send(.couldNotSave)
    }
}
