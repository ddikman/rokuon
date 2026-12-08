import AVFoundation
import Foundation
import RokuonCore
import os

private nonisolated let logger = Logger.rokuon("RecorderFeature")

/// The microphone, through an `AVCaptureSession` with an `AVCaptureAudioFileOutput`.
///
/// A session is made when a recording starts and dropped when it ends, so the microphone is open only while recording.
/// The engine is glue: what the file output reports goes through `CaptureProgress`, which decides what each report
/// means, and this class does what it says. Nothing here runs on a test: `start` opens the real microphone, so the
/// tests of this engine cover its parts, and one test that is skipped unless a person asks for it covers the whole.
///
/// Opening the session blocks, so it is done off the main actor. `start` and `stop` go through `SerialOperations`, so
/// two of those calls never overlap.
///
/// No wait on what the file output reports is unbounded, because both of those calls wait in that line, and so does
/// everything that comes after them, the model and the quit of the app included. A callback that does not come within
/// its limit (`CaptureLimits`) is given up on and the session is taken down, which closes the file. A report that comes
/// after that is ignored.
public final class CaptureRecordingEngine: RecordingEngine {
    public var onDevicesChanged: (() -> Void)?
    public var onInterruption: ((RecordingError) -> Void)?

    /// How long the engine waits for the file output to report, and what it reads from it when the wait is up. A
    /// microphone that is slow to wake, such as a Bluetooth or Continuity one, gets the limit on a start.
    private let limits: CaptureLimits
    /// The line `start` and `stop` wait in. Not private, so that a test can hold it.
    let operations = SerialOperations()
    private let observations = NotificationObservations()
    /// The recording that is under way, or that ended by itself and has not been cleared away yet.
    private(set) var current: ActiveRecording?

    /// Makes an engine that watches for microphones coming and going. It opens no microphone and asks for nothing.
    public convenience init() {
        self.init(limits: .standard)
    }

    /// The same, with the limits and the reading that tests hold.
    init(limits: CaptureLimits) {
        self.limits = limits
        observations.add(AVCaptureDevice.wasConnectedNotification) { [weak self] _ in
            self?.onDevicesChanged?()
        }
        observations.add(AVCaptureDevice.wasDisconnectedNotification) { [weak self] deviceID in
            self?.deviceDisconnected(deviceID)
        }
    }

    // MARK: Permission and devices

    /// The system's answer for the app, read without asking.
    public var permission: MicrophonePermission {
        MicrophonePermission(status: AVCaptureDevice.authorizationStatus(for: .audio))
    }

    /// Shows the system's prompt the first time, and answers at once after that.
    public func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    public func availableDevices() -> [AudioInputDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external],
            mediaType: .audio,
            position: .unspecified,
        )
        .devices
        .map { AudioInputDevice(id: $0.uniqueID, name: $0.localizedName) }
    }

    // MARK: Recording

    public func start(deviceID: String?, format: RecordingFormat, to url: URL) async throws {
        try await operations.run {
            try await begin(deviceID: deviceID, format: format, to: url)
        }
    }

    /// Stops recording and returns once the file is closed. It throws the problem the file ended with, if any, and the
    /// file is kept all the same. It does nothing when nothing records.
    ///
    /// When the file output does not say that the file is closed within the limit, the session is taken down, which
    /// closes it, and this throws `couldNotSave`: the file is there, and may not be whole.
    public func stop() async throws {
        try await operations.run {
            guard let active = current else { return }
            if active.progress.requestStop() {
                active.output.stopRecording()
            }
            let problem = await waitForTheFileToClose(of: active)
            await retire(active)
            if let problem {
                throw problem
            }
        }
    }

    /// The loudest channel, from 0 to 1, read from the connection that feeds the file. It is read only while data is
    /// being written, so nothing here touches the session while it is being started or stopped.
    public var level: Float {
        guard let active = current, active.progress.phase == .recording else { return 0 }
        let decibels = active.output.connections.flatMap(\.audioChannels).map(\.averagePowerLevel)
        return LevelScale.normalized(channelDecibels: decibels)
    }

    // MARK: Steps

    private func begin(deviceID: String?, format: RecordingFormat, to url: URL) async throws {
        if let leftover = current {
            // A recording that ended by itself and has not been cleared away yet.
            await retire(leftover)
        }
        // The model asks before it starts. Making an input for a microphone the person has not allowed would show the
        // system's prompt from here, so this refuses instead.
        guard permission == .granted else {
            logger.error("Recording was asked for while the microphone is not allowed")
            throw RecordingError.couldNotStart
        }
        guard !FileManager.default.fileExists(atPath: url.path) else {
            logger.error("Not recording over \(url.lastPathComponent): the file is there already")
            throw RecordingError.couldNotStart
        }

        let active = ActiveRecording()
        adopt(active)
        do {
            active.deviceID = try await Self.open(active.bridge, deviceID: deviceID, format: format)
        } catch {
            await retire(active)
            throw Self.recordingError(from: error)
        }
        watchForTrouble(in: active)
        active.output.startRecording(
            to: url,
            outputFileType: CaptureSettings.fileType(for: format),
            recordingDelegate: active.delegate,
        )
        try await finishStarting(active)
    }

    /// Waits for a recording that was asked to start to begin, and gives it up when it does not. Not private, so that a
    /// test can try it on a recording that was never opened.
    ///
    /// Neither wait is unbounded. The first-data callback is not the only proof that a recording began: when its limit
    /// is up, a file output that has written data counts as recording, and the start returns. One that has written
    /// nothing is given up, and the file output is asked to stop. Its report that the file is closed has a limit too,
    /// and either way the start then fails with `couldNotStart` and the session is taken down.
    func finishStarting(_ active: ActiveRecording) async throws {
        let problem = await waitForTheFirstData(of: active)
        if problem == nil {
            return
        }
        // It did not begin. The file output reports once for every recording asked for, so wait for that report: the
        // file is closed when it comes.
        if active.progress.phase == .stopping {
            active.output.stopRecording()
        }
        _ = await waitForTheFileToClose(of: active)
        await retire(active)
        throw RecordingError.couldNotStart
    }

    /// The problem, or `nil` once data is being written.
    private func waitForTheFirstData(of active: ActiveRecording) async -> RecordingError? {
        guard !active.progress.began.isSent else {
            return await active.progress.began.wait()
        }
        let limit = Task {
            await limits.start()
            // Only a start that is still undecided is looked into, and only when the time ran out.
            if !Task.isCancelled, active.progress.phase == .starting {
                active.progress.startLimitReached(hasWrittenData: limits.hasWrittenData(active.output))
            }
        }
        let problem = await active.progress.began.wait()
        limit.cancel()
        return problem
    }

    /// What the file was closed with: `nil` when it has no problem, `couldNotSave` when the report that it is closed
    /// did not come within the limit.
    private func waitForTheFileToClose(of active: ActiveRecording) async -> RecordingError? {
        guard !active.progress.ended.isSent else {
            return await active.progress.ended.wait()
        }
        let limit = Task {
            await limits.finish()
            if !Task.isCancelled {
                active.progress.finishLimitReached()
            }
        }
        let problem = await active.progress.ended.wait()
        limit.cancel()
        return problem
    }

    /// Takes the session down, and forgets the recording. It can be called again for the same recording.
    private func retire(_ active: ActiveRecording) async {
        guard !active.isRetired else { return }
        active.isRetired = true
        if current === active {
            current = nil
        }
        active.observations.removeAll()
        active.events.finish()
        await Self.close(active.bridge)
    }

    // MARK: What the file output reports

    /// Makes `active` the recording the engine follows, and starts reading what its file output reports. Not private,
    /// so that a test can give the engine a recording that is never opened and report to it by hand.
    func adopt(_ active: ActiveRecording) {
        current = active
        let events = active.eventStream
        Task { [weak self] in
            for await event in events {
                self?.deliver(event, to: active)
            }
        }
    }

    /// What the file output reported, acted on. Not private, so that a test can report to the engine by hand.
    func deliver(_ event: CaptureEvent, to active: ActiveRecording) {
        switch event {
        case .started:
            active.progress.started()
        case .finished(let problem):
            if case .endedByItself(let error) = active.progress.finished(problem: problem) {
                endedByItself(active, error: error)
            }
        }
    }

    /// The recording ended without being asked to. The file is closed, so this clears the recording away and tells the
    /// model. If a stop or a new start got there first, it has dealt with the recording and there is nothing to tell.
    private func endedByItself(_ active: ActiveRecording, error: RecordingError) {
        Task {
            await operations.run {
                guard !active.isRetired else { return }
                await retire(active)
                onInterruption?(error)
            }
        }
    }

    // MARK: Trouble

    private func watchForTrouble(in active: ActiveRecording) {
        active.observations.add(AVCaptureSession.runtimeErrorNotification, object: active.session) {
            [weak self, weak active] _ in
            if let self, let active {
                interrupt(active)
            }
        }
    }

    private func deviceDisconnected(_ deviceID: String?) {
        onDevicesChanged?()
        if let deviceID, let active = current, active.deviceID == deviceID {
            interrupt(active)
        }
    }

    /// Ends a recording whose session failed or whose microphone went away. Closing the file is up to the file output,
    /// and when it reports, the recording is told as having ended by itself.
    private func interrupt(_ active: ActiveRecording) {
        if active.progress.interrupt(by: .interrupted) {
            active.output.stopRecording()
        }
    }

    // MARK: The session

    /// Opens the microphone and starts the session, and returns the unique ID of the microphone it opened. It blocks,
    /// so it runs off the main actor.
    @concurrent
    private static func open(
        _ bridge: CaptureBridge,
        deviceID: String?,
        format: RecordingFormat,
    ) async throws -> String {
        // The model has asked for permission by now. This is the one place an input is made, and making one for a
        // microphone that is not allowed would show the system's prompt, so it looks once more.
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            throw RecordingError.couldNotStart
        }
        // A microphone that was asked for by name and is gone is an error, not a reason to use another one.
        let device: AVCaptureDevice?
        if let deviceID {
            device = AVCaptureDevice(uniqueID: deviceID)
        } else {
            device = AVCaptureDevice.default(for: .audio)
        }
        guard let device else {
            throw RecordingError.noInputDevice
        }
        let input: AVCaptureDeviceInput
        do {
            input = try AVCaptureDeviceInput(device: device)
        } catch {
            logger.error("Couldn't open the microphone: \(String(describing: error), privacy: .public)")
            throw RecordingError.couldNotStart
        }
        let session = bridge.session
        let output = bridge.output
        guard session.canAddInput(input), session.canAddOutput(output) else {
            logger.error("The session would not take the microphone or the file output")
            throw RecordingError.couldNotStart
        }

        let captureFormat = CaptureFormat(port: input.ports.first { $0.mediaType == .audio })
        output.audioSettings = CaptureSettings.audioSettings(
            for: format,
            sampleRate: captureFormat.sampleRate,
            channels: captureFormat.channels,
        )
        session.beginConfiguration()
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
        session.startRunning()
        guard session.isRunning else {
            logger.error("The capture session did not start running")
            throw RecordingError.couldNotStart
        }
        return device.uniqueID
    }

    /// Stops the session. It blocks, so it runs off the main actor.
    @concurrent
    private static func close(_ bridge: CaptureBridge) async {
        bridge.session.stopRunning()
    }

    private static func recordingError(from error: any Error) -> RecordingError {
        if let error = error as? RecordingError {
            return error
        }
        logger.error("Recording failed to start: \(String(describing: error), privacy: .public)")
        return .couldNotStart
    }
}

/// Carries the capture session and its file output into the one background call that opens or closes the session.
///
/// Neither is `Sendable`, but `startRunning` and `stopRunning` block, and are meant to be called off the main thread.
/// This is the only unchecked-`Sendable` type in the module, and it is safe because:
/// - the engine makes those calls one at a time, through `SerialOperations`, so two calls to the session never overlap;
/// - while one is under way the main actor leaves the session alone: `level` reads the connection only while data is
///   being written, and the notifications that end a recording do nothing until then.
private nonisolated struct CaptureBridge: @unchecked Sendable {
    let session: AVCaptureSession
    let output: AVCaptureAudioFileOutput
}

/// One recording's session and file output, the delegate that hears from the output, and how far it has got.
///
/// Making one opens nothing: the session has no input until the engine adds one, and runs only once it is started.
final class ActiveRecording {
    let session = AVCaptureSession()
    let output = AVCaptureAudioFileOutput()
    let delegate: FileOutputDelegate
    /// What the delegate reports, read once by the engine.
    let eventStream: AsyncStream<CaptureEvent>
    let events: AsyncStream<CaptureEvent>.Continuation
    let progress = CaptureProgress()
    fileprivate let observations = NotificationObservations()
    /// The unique ID of the microphone that was opened, once it is.
    var deviceID: String?
    /// Whether the session has been taken down.
    var isRetired = false

    init() {
        let pair = AsyncStream.makeStream(of: CaptureEvent.self)
        eventStream = pair.stream
        events = pair.continuation
        delegate = FileOutputDelegate(events: pair.continuation)
    }

    fileprivate var bridge: CaptureBridge {
        CaptureBridge(session: session, output: output)
    }
}

/// Notification observers that are removed when this goes away.
nonisolated private final class NotificationObservations {
    private var tokens: [any NSObjectProtocol] = []

    /// Calls `handler` on the main actor when `name` is posted for `object`, or for anything when `object` is `nil`.
    /// It is given the unique ID of the capture device the notification is about, if it is about one.
    func add(
        _ name: Notification.Name,
        object: AnyObject? = nil,
        handler: @escaping @MainActor @Sendable (String?) -> Void,
    ) {
        let token = NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) {
            notification in
            let deviceID = (notification.object as? AVCaptureDevice)?.uniqueID
            // The observer runs on the main queue, which is where the main actor runs.
            MainActor.assumeIsolated { handler(deviceID) }
        }
        tokens.append(token)
    }

    func removeAll() {
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
        tokens = []
    }

    deinit {
        removeAll()
    }
}

extension MicrophonePermission {
    /// What the system's authorisation status for the microphone means to the app.
    nonisolated init(status: AVAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .undetermined
        case .authorized: self = .granted
        case .denied, .restricted: self = .denied
        @unknown default: self = .denied
        }
    }
}
