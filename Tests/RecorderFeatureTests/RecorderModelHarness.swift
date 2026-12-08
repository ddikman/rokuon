import Foundation
import RokuonCore
import RokuonTestSupport
import Testing

@testable import RecorderFeature

/// A time the tests can move: the model reads the clock through the closure it is given.
final class TestClock {
    var now: Date

    init(now: Date) {
        self.now = now
    }

    func advance(by seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
    }
}

/// A `RecorderModel` over an engine, a manual ticker, a temporary folder, a clock and a preferences suite of its own,
/// plus what the model told the app.
///
/// The suite is named by a path inside a temporary folder of the test's own. The API does not document suites that are
/// named by a path. In practice `UserDefaults` keeps the property list of one at that path, instead of in
/// `~/Library/Preferences`, where even `removePersistentDomain(forName:)` leaves an empty file behind for every suite
/// that was written to. `RecorderModelHarnessTests` checks where the file goes, inside the folder only, so that a system
/// that stops doing it fails there. `tearDown` removes the suite and both folders: `defer { harness.tearDown() }`.
final class Harness {
    /// 2026-12-08 14:32:10 on the wall clock of the machine that runs the test, whatever its time zone or calendar.
    static func startTime() throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let components = DateComponents(year: 2026, month: 12, day: 8, hour: 14, minute: 32, second: 10)
        return try #require(calendar.date(from: components))
    }

    let engine: any RecordingEngine
    let ticker = ManualTicker()
    /// Where the model puts its recordings.
    let directory: TemporaryDirectory
    /// Where the suite's property list goes.
    let preferencesDirectory: TemporaryDirectory
    let clock: TestClock
    let defaults: UserDefaults
    let suiteName: String
    /// The model under test, made on first use so that it sees the preferences `init` has filled in.
    private(set) lazy var model = makeModel()
    /// What the model asked the system to open.
    private(set) var openedURLs: [URL] = []
    /// What the model reported through `onFinished`, in order.
    private(set) var finished: [URL] = []
    /// How many times the model said it was about to start.
    private(set) var willStartCalls = 0

    /// - Parameters:
    ///   - storedDeviceID: What the preferences already hold as the chosen microphone, from an earlier run.
    ///   - storedFormat: What they hold as the chosen format.
    init(engine: any RecordingEngine, storedDeviceID: String? = nil, storedFormat: String? = nil) throws {
        self.engine = engine
        directory = try TemporaryDirectory()
        preferencesDirectory = try TemporaryDirectory()
        clock = TestClock(now: try Self.startTime())
        suiteName = preferencesDirectory.url.appendingPathComponent("preferences").path
        defaults = try #require(UserDefaults(suiteName: suiteName))
        if let storedDeviceID {
            defaults.set(storedDeviceID, forKey: "recorder.deviceID")
        }
        if let storedFormat {
            defaults.set(storedFormat, forKey: "recorder.format")
        }
    }

    /// A model over the same engine, folder, clock and preferences, as a later launch of the app would make.
    func makeModel() -> RecorderModel {
        let model = RecorderModel(
            engine: engine,
            ticker: ticker,
            directory: { [directory] in directory.url },
            defaults: defaults,
            now: { [clock] in clock.now },
            openURL: { [unowned self] url in openedURLs.append(url) },
        )
        model.onWillStart = { [unowned self] in willStartCalls += 1 }
        model.onFinished = { [unowned self] url in finished.append(url) }
        return model
    }

    /// Where the model should put a recording called `name`.
    func url(_ name: String) -> URL {
        directory.url.appendingPathComponent(name)
    }

    func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        preferencesDirectory.remove()
        directory.remove()
    }
}

/// A point in an engine's work where a test can hold it, to act while the model is half way through something.
///
/// The engine calls `pass()`. When the checkpoint is gated, the first call waits there until the test calls
/// `release()`, and the test can wait with `waitUntilReached()` until the engine is at it. Later calls, and calls
/// to a checkpoint that is not gated, go straight through.
final class Checkpoint {
    var isGated = false
    private(set) var passes = 0
    private var hasHeldOne = false
    private var isReleased = false
    private var reachedWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    /// The engine's side.
    func pass() async {
        passes += 1
        guard isGated, !hasHeldOne else { return }
        hasHeldOne = true
        reachedWaiter?.resume()
        reachedWaiter = nil
        guard !isReleased else { return }
        await withCheckedContinuation { releaseWaiter = $0 }
    }

    /// The test's side: returns once the engine is waiting at the checkpoint.
    func waitUntilReached() async {
        guard !hasHeldOne else { return }
        await withCheckedContinuation { reachedWaiter = $0 }
    }

    /// The test's side: lets the held call go on.
    func release() {
        isReleased = true
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

/// An engine the test steers: it can be held at the start of each of its calls, and it leaves a file with as many
/// bytes as the test says, so the model's handling of empty and missing files can be tried.
final class ScriptedEngine: RecordingEngine {
    var permission = MicrophonePermission.granted
    var devices: [AudioInputDevice] = []
    var onDevicesChanged: (() -> Void)?
    var onInterruption: ((RecordingError) -> Void)?
    var level: Float = 0

    /// Held when the model asks for permission, which is then given.
    let permissionRequest = Checkpoint()
    /// Held inside `start`, after the file is written.
    let startCall = Checkpoint()
    /// Held inside `stop`, before it returns.
    let stopCall = Checkpoint()

    /// How many bytes `start` leaves at the URL; `nil` leaves no file.
    var bytesWrittenOnStart: Int? = 16
    var startError: RecordingError?
    var stopError: RecordingError?

    private(set) var starts: [FakeRecordingEngine.Start] = []
    private(set) var stops = 0

    func requestPermission() async -> Bool {
        await permissionRequest.pass()
        permission = .granted
        return true
    }

    func availableDevices() -> [AudioInputDevice] {
        devices
    }

    func start(deviceID: String?, format: RecordingFormat, to url: URL) async throws {
        starts.append(FakeRecordingEngine.Start(deviceID: deviceID, format: format, url: url))
        if let bytesWrittenOnStart {
            try Data(count: bytesWrittenOnStart).write(to: url)
        }
        await startCall.pass()
        if let startError {
            throw startError
        }
    }

    func stop() async throws {
        stops += 1
        await stopCall.pass()
        if let stopError {
            throw stopError
        }
    }

    /// The capture ends by itself, as when the microphone is unplugged.
    func interrupt(_ error: RecordingError = .interrupted) {
        onInterruption?(error)
    }
}
