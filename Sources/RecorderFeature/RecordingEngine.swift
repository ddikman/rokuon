import Foundation

/// Whether the app may use the microphone.
public nonisolated enum MicrophonePermission: Sendable {
    /// The person has not been asked yet.
    case undetermined
    case granted
    /// The person said no, or a profile does not allow it.
    case denied
}

/// Why a recording could not start or ended before the person stopped it. The message is what the person sees.
public nonisolated enum RecordingError: LocalizedError, Equatable, Sendable {
    case noInputDevice
    case couldNotStart
    /// The microphone went away, or capture failed, while recording. What was captured so far is kept.
    case interrupted
    case couldNotSave

    public var errorDescription: String? {
        switch self {
        case .noInputDevice: "No microphone was found."
        case .couldNotStart: "Couldn't start recording."
        case .interrupted: "Recording stopped because the microphone was disconnected."
        case .couldNotSave: "Couldn't save the recording."
        }
    }
}

/// The seam over the microphone and the file it records to. `CaptureRecordingEngine` is the live one and
/// `FakeRecordingEngine` the one for tests and previews.
///
/// An engine records one file at a time. It never overwrites a file: `start` is given a name nothing has yet.
public protocol RecordingEngine: AnyObject {
    /// What the person has allowed. Reading it never asks.
    var permission: MicrophonePermission { get }

    /// Asks for microphone access, which shows the system's prompt the first time, and says whether it was given.
    func requestPermission() async -> Bool

    /// The microphones that are connected now. The system default input is not among them: the model offers that
    /// itself, as `nil`.
    func availableDevices() -> [AudioInputDevice]

    /// Called when a microphone is connected or disconnected, so the list should be read again.
    var onDevicesChanged: (() -> Void)? { get set }

    /// Called when capture ends by itself while recording: the microphone went away, the disk filled, or capture
    /// failed. The engine has already closed the file, so whatever was captured is on disk.
    var onInterruption: ((RecordingError) -> Void)? { get set }

    /// Starts recording to `url`. `deviceID` picks the microphone, and `nil` follows the system default input.
    /// It returns once recording has begun, and throws `RecordingError` when it cannot.
    func start(deviceID: String?, format: RecordingFormat, to url: URL) async throws

    /// Stops recording and finalises the file given to `start`. It returns once the file is complete, and does
    /// nothing when nothing is recording.
    func stop() async throws

    /// The input level from 0 (silence) to 1 (full scale) while recording, and 0 otherwise. Read it on each tick.
    var level: Float { get }
}
