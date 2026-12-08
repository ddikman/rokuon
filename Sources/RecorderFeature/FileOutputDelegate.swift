import AVFoundation
import Foundation

/// What the file output reports, in the order it reports it.
nonisolated enum CaptureEvent: Equatable, Sendable {
    /// Data has begun to be written to the file.
    case started
    /// The file is closed. The problem is what went wrong in the app's own words, or `nil`.
    case finished(RecordingError?)
}

/// Hears the file output's callbacks and turns them into events on a stream.
///
/// AVFoundation calls these methods on a queue of its own, so the class is `nonisolated`: a main-actor method called
/// from there would trap. It holds only the stream's continuation, which is `Sendable`, so the class is `Sendable`
/// with nothing unchecked. Whoever reads the stream moves to the main actor, and the stream keeps the order.
///
/// The stream ends with the finish, so nothing that comes after it is delivered.
nonisolated final class FileOutputDelegate: NSObject, AVCaptureFileOutputRecordingDelegate, Sendable {
    private let events: AsyncStream<CaptureEvent>.Continuation

    init(events: AsyncStream<CaptureEvent>.Continuation) {
        self.events = events
    }

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didStartRecordingTo fileURL: URL,
        from connections: [AVCaptureConnection],
    ) {
        events.yield(.started)
    }

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: (any Error)?,
    ) {
        events.yield(.finished(CaptureEnd.problem(from: error)))
        events.finish()
    }
}
