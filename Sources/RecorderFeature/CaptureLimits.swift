import AVFoundation
import CoreMedia

/// How long the capture engine waits on the capture session, and how it can tell that a recording has begun when the
/// callback that says so does not come, as values the engine is given.
///
/// The engine trusts no callback without limit: if one never came, every later start and stop would queue behind it
/// and the app could not quit. Tests give the engine limits they hold, so none of them waits for time to pass.
struct CaptureLimits {
    /// How long the engine waits for a recording to begin.
    static let startWait = Duration.seconds(10)
    /// How long it waits for the file to close once it has asked the file output to stop. Like the start limit, long
    /// enough for a slow disk or a microphone that is slow to wake, and short enough that a lost callback shows.
    static let finishWait = Duration.seconds(10)

    /// Returns when the time to wait for a recording to begin is up. The engine cancels it when the callback comes
    /// first, so it must return when it is cancelled, as `Task.sleep` does.
    var start: @MainActor () async -> Void
    /// Returns when the time to wait for the file to close is up, with the same cancellation.
    var finish: @MainActor () async -> Void
    /// Whether the file output has written data to its file. It is read once, when the start limit is up.
    var hasWrittenData: @MainActor (AVCaptureAudioFileOutput) -> Bool

    /// The limits of the app: ten seconds each, and the file output's own word for whether data has been written.
    static let standard = CaptureLimits(
        start: { try? await Task.sleep(for: startWait) },
        finish: { try? await Task.sleep(for: finishWait) },
        hasWrittenData: { output in
            output.recordedFileSize > 0 || CMTimeGetSeconds(output.recordedDuration) > 0
        },
    )
}
