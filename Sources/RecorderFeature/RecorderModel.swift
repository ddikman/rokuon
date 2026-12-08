import AppKit
import Foundation
import Observation
import RokuonCore
import os

private let logger = Logger.rokuon("RecorderFeature")

/// Recording as the person sees it: one button that starts and stops, a clock, a level, the microphone and format
/// they chose, and what went wrong.
///
/// The model owns the order of things; the engine owns the microphone and the file. A recording goes
/// `idle` → `starting` → `recording` → `finishing` → `idle`. Features never import each other, so the app is told
/// about it through two closures: `onWillStart` (pause playback) and `onFinished` (add the file to the list).
///
/// The model creates files only under names nothing has, and deletes nothing but an empty file of its own that a
/// recording left behind: whatever has content in it is kept.
@Observable
public final class RecorderModel {
    public enum Status: Equatable, Sendable {
        case idle
        /// Asked the engine to start and waiting for it.
        case starting
        case recording
        /// Asked the engine to stop and waiting for the file to be complete.
        case finishing
    }

    /// The preferences keys the person's choices are kept under.
    private enum Key {
        static let deviceID = "recorder.deviceID"
        static let format = "recorder.format"
    }

    /// How often the clock and the level are read while recording.
    private static let tickInterval: TimeInterval = 0.05

    public private(set) var status = Status.idle {
        didSet {
            if oldValue == .starting && status != .starting {
                resumeStartWaiters()
            }
        }
    }
    /// Seconds recorded so far, from the injected clock.
    public private(set) var elapsed: TimeInterval = 0
    /// The input level from 0 to 1, read on each tick.
    public private(set) var level: Float = 0
    /// The microphones connected now, not counting System Default.
    public private(set) var devices: [AudioInputDevice]
    /// The microphone the person chose, or `nil` for System Default. It is remembered even when that microphone is
    /// not connected, and is used again when it is.
    public var selectedDeviceID: String? {
        didSet {
            if let selectedDeviceID {
                defaults?.set(selectedDeviceID, forKey: Key.deviceID)
            } else {
                defaults?.removeObject(forKey: Key.deviceID)
            }
        }
    }
    public var format: RecordingFormat {
        didSet {
            defaults?.set(format.rawValue, forKey: Key.format)
        }
    }
    /// The name of the file being recorded, while there is one.
    public private(set) var currentFileName: String?
    /// Whether the last try was turned away because the person has not allowed the microphone. It is cleared by the
    /// next try that is not.
    public private(set) var needsMicrophoneAccess = false
    /// What went wrong the last time, in words for the person, until the next try or `dismissError()`.
    public private(set) var errorMessage: String?

    /// Called just before the engine starts, so the app can pause playback.
    @ObservationIgnored public var onWillStart: (() -> Void)?
    /// Called with the file whenever a recording ends and a file with content is there: after a stop, a failed stop,
    /// a start that failed once the file had audio, or a capture that ended by itself.
    @ObservationIgnored public var onFinished: ((URL) -> Void)?

    @ObservationIgnored private let engine: any RecordingEngine
    @ObservationIgnored private let ticker: any Ticker
    @ObservationIgnored private let directory: () throws -> URL
    /// Where the choices are kept. `nil` remembers nothing, which is what a preview wants.
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let openURL: (URL) -> Void
    /// The file of the recording that is being started or made.
    @ObservationIgnored private var recordingURL: URL?
    @ObservationIgnored private var startedAt: Date?
    /// Whether the system's microphone prompt is up, so that a second press of Record does not ask again.
    @ObservationIgnored private var isAskingForPermission = false
    /// What the engine reported if the capture ended by itself while it was still starting. `start()` deals with it
    /// when the engine returns, so one place at a time owns each phase.
    @ObservationIgnored private var interruptionDuringStart: RecordingError?
    /// The stop that is under way. A second `stop()` waits on it, so that it too returns only when the file is
    /// complete.
    @ObservationIgnored private var stopTask: Task<Void, Never>?
    /// Callers of `stop()` that are waiting for a recording that is still starting.
    @ObservationIgnored private var startWaiters: [CheckedContinuation<Void, Never>] = []

    /// - Parameters:
    ///   - engine: The microphone and the file.
    ///   - ticker: The clock that drives the elapsed time and the level, a `ManualTicker` in tests.
    ///   - directory: Where recordings go, asked each time one starts so that a folder that is deleted in between is
    ///     made again.
    ///   - defaults: Where the chosen microphone and format are remembered.
    ///   - now: The wall clock, which names the file and measures the elapsed time.
    public convenience init(
        engine: any RecordingEngine,
        ticker: any Ticker,
        directory: @escaping () throws -> URL,
        defaults: UserDefaults,
        now: @escaping () -> Date = Date.init,
    ) {
        self.init(
            engine: engine,
            ticker: ticker,
            directory: directory,
            defaults: defaults,
            now: now,
            openURL: { url in
                if !NSWorkspace.shared.open(url) {
                    logger.error("The system would not open \(url.absoluteString, privacy: .public)")
                }
            },
        )
    }

    /// The model over the real microphone and clock, the recordings folder and the app's own preferences. `AppFeature`
    /// makes it once. Nothing in a test or a preview calls this: a recording started on it uses the real microphone.
    public static func live() -> RecorderModel {
        RecorderModel(
            engine: CaptureRecordingEngine(),
            ticker: TimerTicker(),
            directory: { try RokuonDirectories.recordings() },
            defaults: .standard,
        )
    }

    /// The same, with the way to open a URL given too, so that a test can see which one the model asks for, and with
    /// the option of no `defaults`, for a model that remembers nothing.
    init(
        engine: any RecordingEngine,
        ticker: any Ticker,
        directory: @escaping () throws -> URL,
        defaults: UserDefaults?,
        now: @escaping () -> Date,
        openURL: @escaping (URL) -> Void,
    ) {
        self.engine = engine
        self.ticker = ticker
        self.directory = directory
        self.defaults = defaults
        self.now = now
        self.openURL = openURL
        devices = engine.availableDevices()
        selectedDeviceID = defaults?.string(forKey: Key.deviceID).flatMap { $0.isEmpty ? nil : $0 }
        format = defaults?.string(forKey: Key.format).flatMap(RecordingFormat.init(rawValue:)) ?? .wav

        engine.onDevicesChanged = { [weak self] in
            self?.refreshDevices()
        }
        engine.onInterruption = { [weak self] error in
            self?.captureEnded(by: error)
        }
    }

    // MARK: What the views read

    public var isRecording: Bool {
        status == .recording
    }

    /// Whether a recording is being started, made or finished, so that its options cannot change under it.
    public var isBusy: Bool {
        status != .idle
    }

    /// `System Default`, or the name of the chosen microphone while it is connected.
    public var selectedDeviceName: String {
        devices.first { $0.id == selectedDeviceID }?.name ?? "System Default"
    }

    /// The chosen microphone's id while it is connected, and `nil` (System Default) otherwise: the one the engine is
    /// asked for, and the one the menu puts its check mark on.
    var effectiveDeviceID: String? {
        devices.first { $0.id == selectedDeviceID }?.id
    }

    // MARK: Actions

    /// Starts when idle and stops when recording, which is what the record button and ⌘R do. While a recording is
    /// being started or finished it does nothing.
    public func toggle() async {
        switch status {
        case .idle: await start()
        case .recording: await stop()
        case .starting, .finishing: break
        }
    }

    /// Starts a recording to a new file in the recordings folder. It does nothing unless the model is idle.
    ///
    /// The order is: ask for the microphone if the person has not been asked, and show the notice if it is refused;
    /// tell the app (`onWillStart`); pick a name nothing has; start the engine. Whatever fails shows its message and
    /// leaves the model idle.
    public func start() async {
        guard status == .idle, !isAskingForPermission else { return }
        errorMessage = nil
        guard await hasMicrophoneAccess() else {
            needsMicrophoneAccess = true
            return
        }
        needsMicrophoneAccess = false

        onWillStart?()
        status = .starting
        devices = engine.availableDevices()
        let url: URL
        do {
            url = try newRecordingURL()
        } catch {
            logger.error("Couldn't choose a file: \(String(describing: error), privacy: .public)")
            failToStart(with: .couldNotStart)
            return
        }
        recordingURL = url

        do {
            try await engine.start(deviceID: effectiveDeviceID, format: format, to: url)
        } catch {
            // The engine may have got audio into the file before it failed, so this ends like any other recording that
            // went wrong: a file with content is kept and reported, and one without is removed.
            let reason = takeInterruptionDuringStart() ?? Self.recordingError(from: error, otherwise: .couldNotStart)
            endRecording(reporting: reason)
            return
        }
        if let interruption = takeInterruptionDuringStart() {
            endRecording(reporting: interruption)
            return
        }
        currentFileName = url.lastPathComponent
        startedAt = now()
        elapsed = 0
        level = 0
        status = .recording
        ticker.start(every: Self.tickInterval) { [weak self] in
            self?.tick()
        }
    }

    /// Stops and saves the recording, and returns once the file is complete. It does nothing unless recording.
    ///
    /// Called while the recording is still starting, it waits for the start and then stops. Called while a stop is
    /// under way, it waits for that one. So the app can await it when it quits and know the file is whole.
    public func stop() async {
        if status == .starting {
            await withCheckedContinuation { startWaiters.append($0) }
        }
        if let stopTask {
            await stopTask.value
            return
        }
        guard status == .recording else { return }
        status = .finishing
        ticker.stop()
        let task = Task {
            await finishStopping()
        }
        stopTask = task
        await task.value
    }

    /// Opens the Microphone page of Privacy & Security in System Settings.
    public func openMicrophoneSettings() {
        guard
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        else {
            logger.error("The Microphone settings address is not a valid URL")
            return
        }
        openURL(url)
    }

    public func dismissError() {
        errorMessage = nil
    }

    // MARK: Previews

    /// Puts the model in a state to be drawn, without going through the engine. Only `RecorderModel.preview` calls it.
    func setPreviewState(
        status: Status,
        elapsed: TimeInterval,
        level: Float,
        fileName: String?,
        needsMicrophoneAccess: Bool,
    ) {
        self.status = status
        self.elapsed = elapsed
        self.level = level.isNaN ? 0 : min(max(level, 0), 1)
        currentFileName = fileName
        self.needsMicrophoneAccess = needsMicrophoneAccess
    }

    // MARK: Steps

    /// Whether recording may go on: yes when allowed, no when refused, and the answer to the system's prompt when the
    /// person has not been asked.
    private func hasMicrophoneAccess() async -> Bool {
        switch engine.permission {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            isAskingForPermission = true
            defer { isAskingForPermission = false }
            return await engine.requestPermission()
        }
    }

    /// `Recording 2026-12-08 at 14.32.10.wav` in the recordings folder, or the first of ` 2`, ` 3`, ... that is free.
    private func newRecordingURL() throws -> URL {
        let folder = try directory()
        let name = FileNaming.recordingBaseName(at: now(), timeZone: .autoupdatingCurrent)
        return FileNaming.uniqueURL(for: folder.appendingPathComponent("\(name).\(format.fileExtension)"))
    }

    private func failToStart(with error: RecordingError) {
        recordingURL = nil
        status = .idle
        errorMessage = error.errorDescription
    }

    private func takeInterruptionDuringStart() -> RecordingError? {
        defer { interruptionDuringStart = nil }
        return interruptionDuringStart
    }

    private func finishStopping() async {
        var failure: RecordingError?
        do {
            try await engine.stop()
        } catch {
            failure = Self.recordingError(from: error, otherwise: .couldNotSave)
        }
        stopTask = nil
        endRecording(reporting: failure)
    }

    private func tick() {
        guard status == .recording, let startedAt else { return }
        elapsed = max(now().timeIntervalSince(startedAt), 0)
        let reported = engine.level
        level = reported.isNaN ? 0 : min(max(reported, 0), 1)
    }

    /// The capture ended by itself, and the engine has closed the file.
    private func captureEnded(by error: RecordingError) {
        switch status {
        case .starting:
            interruptionDuringStart = error
        case .recording:
            endRecording(reporting: error)
        case .idle, .finishing:
            // Nothing is recording, or `stop()` is already ending it.
            break
        }
    }

    /// Back to idle, with `error` as the message, and the app told about the file if it has content. A file with
    /// nothing in it is no recording: it is removed, and the person is told unless something else was wrong.
    private func endRecording(reporting error: RecordingError?) {
        let url = recordingURL
        ticker.stop()
        status = .idle
        elapsed = 0
        level = 0
        currentFileName = nil
        recordingURL = nil
        startedAt = nil

        var message = error
        var finished: URL?
        if let url {
            switch FileState(at: url) {
            case .hasContent:
                finished = url
            case .empty:
                removeFileIfEmpty(at: url)
                message = message ?? .couldNotSave
            case .missing:
                message = message ?? .couldNotSave
            }
        }
        if let message {
            errorMessage = message.errorDescription
        }
        if let finished {
            onFinished?(finished)
        }
    }

    private func removeFileIfEmpty(at url: URL) {
        guard FileState(at: url) == .empty else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            logger.error("Couldn't remove \(url.lastPathComponent): \(String(describing: error), privacy: .public)")
        }
    }

    private func refreshDevices() {
        devices = engine.availableDevices()
    }

    private func resumeStartWaiters() {
        let waiters = startWaiters
        startWaiters = []
        for waiter in waiters {
            waiter.resume()
        }
    }

    private static func recordingError(from error: any Error, otherwise fallback: RecordingError) -> RecordingError {
        if let error = error as? RecordingError {
            return error
        }
        logger.error("Recording failed: \(String(describing: error), privacy: .public)")
        return fallback
    }
}

/// What is at the path of a recording.
private enum FileState {
    case missing
    /// A regular file with nothing in it.
    case empty
    case hasContent

    init(at url: URL) {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else {
            self = .missing
            return
        }
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        let isRegularFile = (attributes[.type] as? FileAttributeType) == .typeRegular
        self = size == 0 && isRegularFile ? .empty : .hasContent
    }
}
