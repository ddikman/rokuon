import Foundation
import RokuonCore
import Testing

@testable import RecorderFeature

struct RecorderModelTests {
    private static let wavName = "Recording 2026-12-08 at 14.32.10.wav"
    private static let builtIn = AudioInputDevice(id: "built-in", name: "MacBook Pro Microphone")
    private static let usb = AudioInputDevice(id: "usb", name: "USB Microphone")

    // MARK: Starting

    @Test func startRecordsToTimestampedWav() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        var startsSeenByWillStart: [Int] = []
        harness.model.onWillStart = { startsSeenByWillStart.append(engine.starts.count) }

        await harness.model.start()

        let expected = FakeRecordingEngine.Start(deviceID: nil, format: .wav, url: harness.url(Self.wavName))
        #expect(harness.model.status == .recording)
        #expect(harness.model.isRecording)
        #expect(harness.model.isBusy)
        #expect(engine.starts.last == expected)
        #expect(harness.model.currentFileName == Self.wavName)
        // The app pauses playback in `onWillStart`, so it comes before the engine starts.
        #expect(startsSeenByWillStart == [0])
        #expect(harness.ticker.isRunning)
        #expect(harness.ticker.interval == 0.05)
    }

    @Test func m4aFormatChangesExtension() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        harness.model.format = .m4a

        await harness.model.start()

        let name = "Recording 2026-12-08 at 14.32.10.m4a"
        let expected = FakeRecordingEngine.Start(deviceID: nil, format: .m4a, url: harness.url(name))
        #expect(engine.starts.last == expected)
        #expect(harness.model.currentFileName == name)
    }

    @Test func sameSecondGetsNumberSuffix() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        await harness.model.start()
        await harness.model.stop()
        await harness.model.start()

        let second = "Recording 2026-12-08 at 14.32.10 2.wav"
        #expect(engine.starts.map(\.url) == [harness.url(Self.wavName), harness.url(second)])
        #expect(harness.model.currentFileName == second)
    }

    @Test func aFileAlreadyThereIsLeftAlone() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        let existing = harness.url(Self.wavName)
        try Data("mine".utf8).write(to: existing)

        await harness.model.start()

        #expect(engine.starts.last?.url == harness.url("Recording 2026-12-08 at 14.32.10 2.wav"))
        #expect(try Data(contentsOf: existing) == Data("mine".utf8))
    }

    // MARK: Stopping

    @Test func stopFinalisesAndReports() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()
        engine.level = 0.5
        harness.clock.advance(by: 2)
        harness.ticker.fire()
        #expect(harness.model.elapsed > 0)
        #expect(harness.model.level > 0)

        await harness.model.stop()

        #expect(harness.model.status == .idle)
        #expect(!harness.model.isBusy)
        #expect(harness.finished == [harness.url(Self.wavName)])
        #expect(harness.model.elapsed == 0)
        #expect(harness.model.level == 0)
        #expect(harness.model.currentFileName == nil)
        #expect(harness.model.errorMessage == nil)
        #expect(!harness.ticker.isRunning)
        #expect(!engine.isRecording)
    }

    @Test func tickUpdatesElapsedAndLevel() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()

        engine.level = 0.5
        harness.clock.advance(by: 1.5)
        harness.ticker.fire()

        #expect(abs(harness.model.elapsed - 1.5) < 0.001)
        #expect(harness.model.level == 0.5)
    }

    /// The meter takes 0 to 1 whatever an engine reports.
    @Test(
        arguments: [
            (Float(1.7), Float(1)),
            (Float(-0.3), Float(0)),
            (Float.nan, Float(0)),
            (Float(0.25), Float(0.25)),
        ]
    )
    func tickKeepsTheLevelOnTheMeter(reported: Float, shown: Float) async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()

        engine.level = reported
        harness.ticker.fire()

        #expect(harness.model.level == shown)
    }

    /// The clock the model reads can step backwards; the elapsed time never shows less than nothing.
    @Test func elapsedNeverGoesBelowZero() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()

        harness.clock.advance(by: -30)
        harness.ticker.fire()

        #expect(harness.model.elapsed == 0)
    }

    @Test func toggleStartsThenStops() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        await harness.model.toggle()
        #expect(harness.model.status == .recording)

        await harness.model.toggle()
        #expect(harness.model.status == .idle)
        #expect(harness.finished == [harness.url(Self.wavName)])
    }

    @Test func stopWhenIdleIsHarmless() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        await harness.model.stop()

        #expect(harness.model.status == .idle)
        #expect(harness.finished.isEmpty)
        #expect(harness.model.errorMessage == nil)
        #expect(engine.starts.isEmpty)
    }

    @Test func startWhileRecordingDoesNothing() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()

        await harness.model.start()

        #expect(harness.model.status == .recording)
        #expect(engine.starts.count == 1)
        #expect(harness.willStartCalls == 1)
    }

    // MARK: Permission

    @Test func deniedPermissionShowsNotice() async throws {
        let engine = FakeRecordingEngine(permission: .denied)
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        await harness.model.start()

        #expect(harness.model.status == .idle)
        #expect(harness.model.needsMicrophoneAccess)
        #expect(engine.starts.isEmpty)
        #expect(harness.willStartCalls == 0)
        #expect(!harness.ticker.isRunning)
    }

    @Test func undeterminedPermissionAsksThenRecords() async throws {
        let engine = FakeRecordingEngine(permission: .undetermined)
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        await harness.model.start()

        #expect(engine.permission == .granted)
        #expect(harness.model.status == .recording)
        #expect(!harness.model.needsMicrophoneAccess)
        #expect(engine.starts.count == 1)
    }

    @Test func undeterminedPermissionRefusedShowsNotice() async throws {
        let engine = FakeRecordingEngine(permission: .undetermined)
        engine.grantsOnRequest = false
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        await harness.model.start()

        #expect(harness.model.status == .idle)
        #expect(harness.model.needsMicrophoneAccess)
        #expect(engine.starts.isEmpty)
        #expect(harness.willStartCalls == 0)
    }

    @Test func grantedPermissionClearsNotice() async throws {
        let engine = FakeRecordingEngine(permission: .denied)
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()
        #expect(harness.model.needsMicrophoneAccess)

        engine.permission = .granted
        await harness.model.start()

        #expect(!harness.model.needsMicrophoneAccess)
        #expect(harness.model.status == .recording)
    }

    @Test func openMicrophoneSettingsOpensThePrivacyPane() async throws {
        let engine = FakeRecordingEngine(permission: .denied)
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        harness.model.openMicrophoneSettings()

        let expected = try #require(
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        )
        #expect(harness.openedURLs == [expected])
    }

    // MARK: Failures

    @Test func startFailureShowsMessage() async throws {
        let engine = FakeRecordingEngine()
        engine.startError = .noInputDevice
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        await harness.model.start()

        #expect(harness.model.status == .idle)
        #expect(harness.model.errorMessage == "No microphone was found.")
        #expect(harness.finished.isEmpty)
        #expect(harness.model.currentFileName == nil)
        #expect(!harness.ticker.isRunning)
    }

    @Test func aFolderThatCannotBeMadeMeansRecordingCouldNotStart() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        let model = RecorderModel(
            engine: engine,
            ticker: harness.ticker,
            directory: { throw CocoaError(.fileWriteNoPermission) },
            defaults: harness.defaults,
            now: { [clock = harness.clock] in clock.now },
            openURL: { _ in },
        )

        await model.start()

        #expect(model.status == .idle)
        #expect(model.errorMessage == "Couldn't start recording.")
        #expect(engine.starts.isEmpty)
    }

    @Test func stopFailureStillReportsAnExistingFile() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()
        engine.stopError = .couldNotSave

        await harness.model.stop()

        #expect(harness.model.errorMessage == "Couldn't save the recording.")
        #expect(harness.model.status == .idle)
        #expect(harness.finished == [harness.url(Self.wavName)])
    }

    @Test func interruptionKeepsPartialRecording() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()

        engine.simulateInterruption()

        #expect(harness.model.status == .idle)
        #expect(harness.finished == [harness.url(Self.wavName)])
        #expect(harness.model.errorMessage == "Recording stopped because the microphone was disconnected.")
        #expect(!harness.ticker.isRunning)
        #expect(harness.model.currentFileName == nil)
    }

    @Test func anInterruptionWhileNothingRecordsIsIgnored() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        engine.simulateInterruption()

        #expect(harness.model.status == .idle)
        #expect(harness.model.errorMessage == nil)
        #expect(harness.finished.isEmpty)
    }

    @Test func dismissErrorClearsTheMessage() async throws {
        let engine = FakeRecordingEngine()
        engine.startError = .couldNotStart
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()
        #expect(harness.model.errorMessage != nil)

        harness.model.dismissError()

        #expect(harness.model.errorMessage == nil)
    }

    @Test func aNewAttemptClearsTheOldMessage() async throws {
        let engine = FakeRecordingEngine()
        engine.startError = .couldNotStart
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        await harness.model.start()

        engine.startError = nil
        await harness.model.start()

        #expect(harness.model.errorMessage == nil)
        #expect(harness.model.status == .recording)
    }

    // MARK: Microphones and format

    @Test func selectedDeviceIsPersistedAndUsed() async throws {
        let engine = FakeRecordingEngine(devices: [Self.builtIn, Self.usb])
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        harness.model.selectedDeviceID = "usb"

        #expect(harness.defaults.string(forKey: "recorder.deviceID") == "usb")
        // A later launch reads it back.
        let relaunched = harness.makeModel()
        #expect(relaunched.selectedDeviceID == "usb")
        #expect(relaunched.selectedDeviceName == "USB Microphone")
        await relaunched.start()
        #expect(engine.starts.last?.deviceID == "usb")
    }

    @Test func choosingSystemDefaultForgetsTheMicrophone() async throws {
        let engine = FakeRecordingEngine(devices: [Self.builtIn, Self.usb])
        let harness = try Harness(engine: engine, storedDeviceID: "usb")
        defer { harness.tearDown() }
        #expect(harness.model.selectedDeviceID == "usb")

        harness.model.selectedDeviceID = nil

        #expect(harness.defaults.object(forKey: "recorder.deviceID") == nil)
        #expect(harness.model.selectedDeviceName == "System Default")
        await harness.model.start()
        #expect(engine.starts.last?.deviceID == nil)
    }

    @Test func missingSelectedDeviceFallsBackToSystemDefault() async throws {
        let engine = FakeRecordingEngine(devices: [Self.builtIn])
        let harness = try Harness(engine: engine, storedDeviceID: "gone")
        defer { harness.tearDown() }

        #expect(harness.model.selectedDeviceName == "System Default")
        await harness.model.start()

        #expect(engine.starts.last?.deviceID == nil)
        // The choice is only set aside: it is remembered for when the microphone is back.
        #expect(harness.model.selectedDeviceID == "gone")
        #expect(harness.defaults.string(forKey: "recorder.deviceID") == "gone")
    }

    @Test func aRememberedMicrophoneIsUsedAgainWhenItComesBack() async throws {
        let engine = FakeRecordingEngine(devices: [Self.builtIn])
        let harness = try Harness(engine: engine, storedDeviceID: "usb")
        defer { harness.tearDown() }
        #expect(harness.model.selectedDeviceName == "System Default")

        engine.devices = [Self.builtIn, Self.usb]
        engine.simulateDevicesChanged()

        #expect(harness.model.selectedDeviceName == "USB Microphone")
        await harness.model.start()
        #expect(engine.starts.last?.deviceID == "usb")
    }

    @Test func devicesAreListedFromTheStart() async throws {
        let engine = FakeRecordingEngine(devices: [Self.builtIn, Self.usb])
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        #expect(harness.model.devices == [Self.builtIn, Self.usb])
    }

    @Test func devicesRefreshOnChange() async throws {
        let engine = FakeRecordingEngine(devices: [Self.builtIn])
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        #expect(harness.model.devices == [Self.builtIn])

        engine.devices = [Self.usb]
        engine.simulateDevicesChanged()

        #expect(harness.model.devices == [Self.usb])
    }

    @Test func formatIsPersisted() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }
        #expect(harness.model.format == .wav)

        harness.model.format = .m4a

        #expect(harness.defaults.string(forKey: "recorder.format") == "m4a")
        #expect(harness.makeModel().format == .m4a)
    }

    @Test func aStoredFormatThatIsNotKnownMeansWav() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine, storedFormat: "flac")
        defer { harness.tearDown() }

        #expect(harness.model.format == .wav)
    }

    /// A model that has not recorded and not been asked anything writes nothing to the preferences.
    @Test func makingAModelWritesNoPreferences() async throws {
        let engine = FakeRecordingEngine()
        let harness = try Harness(engine: engine)
        defer { harness.tearDown() }

        _ = harness.model

        #expect(harness.defaults.persistentDomain(forName: harness.suiteName) == nil)
    }
}
