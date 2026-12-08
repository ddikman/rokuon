import AVFoundation
import Foundation

/// An engine for tests, previews and `AppFeature` that never touches a microphone.
///
/// `start` writes a real, valid silent file of a tenth of a second at the URL it is given (16-bit PCM for WAV, AAC
/// for M4A), so code that reads what was recorded has something to read. Everything else is set from outside:
/// permission, devices, the errors to fail with and the level to report.
public final class FakeRecordingEngine: RecordingEngine {
    /// One call to `start`, as the engine received it.
    public struct Start: Equatable, Sendable {
        public let deviceID: String?
        public let format: RecordingFormat
        public let url: URL
    }

    public var permission: MicrophonePermission
    /// What `requestPermission()` answers while the permission is undetermined; the permission follows the answer.
    public var grantsOnRequest = true
    public var devices: [AudioInputDevice]
    /// When set, `start` throws it, and writes no file.
    public var startError: RecordingError?
    /// When set, `stop` throws it after it has ended the recording. The file is already complete.
    public var stopError: RecordingError?
    public var level: Float = 0
    public var onDevicesChanged: (() -> Void)?
    public var onInterruption: ((RecordingError) -> Void)?
    /// Every call to `start`, including the ones that failed, in order.
    public private(set) var starts: [Start] = []
    public private(set) var isRecording = false

    public init(
        permission: MicrophonePermission = .granted,
        devices: [AudioInputDevice] = [AudioInputDevice(id: "built-in", name: "MacBook Pro Microphone")],
    ) {
        self.permission = permission
        self.devices = devices
    }

    public func requestPermission() async -> Bool {
        switch permission {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            permission = grantsOnRequest ? .granted : .denied
            return grantsOnRequest
        }
    }

    public func availableDevices() -> [AudioInputDevice] {
        devices
    }

    /// Records nothing and takes no time, but leaves the file a real recording would. Like the live engine it fails
    /// when the file is already there, and it never overwrites it.
    public func start(deviceID: String?, format: RecordingFormat, to url: URL) async throws {
        starts.append(Start(deviceID: deviceID, format: format, url: url))
        if let startError {
            throw startError
        }
        guard !FileManager.default.fileExists(atPath: url.path) else {
            throw RecordingError.couldNotStart
        }
        do {
            try await Self.writeSilence(in: format, to: url)
        } catch {
            // The file did not exist a moment ago, so whatever is there is this call's own half-written output.
            try? FileManager.default.removeItem(at: url)
            throw RecordingError.couldNotStart
        }
        isRecording = true
    }

    public func stop() async throws {
        guard isRecording else { return }
        isRecording = false
        if let stopError {
            throw stopError
        }
    }

    /// Capture ends by itself, as when the microphone is unplugged: the recording is over and the file is closed.
    public func simulateInterruption(_ error: RecordingError = .interrupted) {
        isRecording = false
        onInterruption?(error)
    }

    public func simulateDevicesChanged() {
        onDevicesChanged?()
    }

    /// A tenth of a second of silence, in the settings the live engine would ask for at 44.1 kHz mono.
    @concurrent
    private static func writeSilence(in format: RecordingFormat, to url: URL) async throws {
        let sampleRate = 44_100.0
        let settings = CaptureSettings.audioSettings(for: format, sampleRate: sampleRate, channels: 1)
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let frames = AVAudioFrameCount(sampleRate / 10)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else {
            throw RecordingError.couldNotStart
        }
        buffer.frameLength = frames
        if let channels = buffer.floatChannelData {
            for channel in 0..<Int(buffer.format.channelCount) {
                channels[channel].update(repeating: 0, count: Int(frames))
            }
        }
        try file.write(from: buffer)
        file.close()
    }
}
