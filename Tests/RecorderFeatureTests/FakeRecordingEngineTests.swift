import Foundation
import RokuonCore
import RokuonTestSupport
import Testing

@testable import RecorderFeature

struct FakeRecordingEngineTests {
    @Test func startWritesAValidWavOfATenthOfASecond() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let engine = FakeRecordingEngine()
        let url = directory.url.appendingPathComponent("take.wav")

        try await engine.start(deviceID: "built-in", format: .wav, to: url)

        let info = try AudioFileInfo.load(from: url)
        #expect(info.formatName == "WAV")
        #expect(info.bitDepth == 16)
        #expect(abs(info.duration - 0.1) < 0.01)
        #expect(engine.isRecording)
        #expect(engine.starts == [FakeRecordingEngine.Start(deviceID: "built-in", format: .wav, url: url)])
    }

    @Test func startWritesAnAacFileForM4a() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let engine = FakeRecordingEngine()
        let url = directory.url.appendingPathComponent("take.m4a")

        try await engine.start(deviceID: nil, format: .m4a, to: url)

        let info = try AudioFileInfo.load(from: url)
        #expect(info.formatName == "AAC")
        #expect(abs(info.duration - 0.1) < 0.05)
    }

    @Test func startFailureLeavesNoFileAndIsRemembered() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let engine = FakeRecordingEngine()
        engine.startError = .noInputDevice
        let url = directory.url.appendingPathComponent("take.wav")

        await #expect(throws: RecordingError.noInputDevice) {
            try await engine.start(deviceID: nil, format: .wav, to: url)
        }

        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(!engine.isRecording)
        #expect(engine.starts.count == 1)
    }

    /// A real engine fails when the file is there already; the fake does too, so a model that picks a taken name
    /// is caught.
    @Test func startNeverOverwritesAFile() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let engine = FakeRecordingEngine()
        let url = directory.url.appendingPathComponent("take.wav")
        try Data("mine".utf8).write(to: url)

        await #expect(throws: RecordingError.couldNotStart) {
            try await engine.start(deviceID: nil, format: .wav, to: url)
        }

        #expect(try Data(contentsOf: url) == Data("mine".utf8))
        #expect(!engine.isRecording)
    }

    @Test func stopEndsTheRecording() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let engine = FakeRecordingEngine()
        try await engine.start(deviceID: nil, format: .wav, to: directory.url.appendingPathComponent("take.wav"))

        try await engine.stop()

        #expect(!engine.isRecording)
    }

    @Test func stopFailureStillEndsTheRecording() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let engine = FakeRecordingEngine()
        try await engine.start(deviceID: nil, format: .wav, to: directory.url.appendingPathComponent("take.wav"))
        engine.stopError = .couldNotSave

        await #expect(throws: RecordingError.couldNotSave) {
            try await engine.stop()
        }

        #expect(!engine.isRecording)
    }

    @Test func stopWhenNothingRecordsDoesNothing() async throws {
        let engine = FakeRecordingEngine()
        engine.stopError = .couldNotSave

        try await engine.stop()

        #expect(!engine.isRecording)
    }

    @Test func requestingPermissionAnswersAsTheSystemWould() async {
        let asked = FakeRecordingEngine(permission: .undetermined)
        #expect(await asked.requestPermission())
        #expect(asked.permission == .granted)

        let refused = FakeRecordingEngine(permission: .undetermined)
        refused.grantsOnRequest = false
        #expect(await refused.requestPermission() == false)
        #expect(refused.permission == .denied)

        // Once decided, asking again changes nothing.
        let denied = FakeRecordingEngine(permission: .denied)
        #expect(await denied.requestPermission() == false)
        #expect(denied.permission == .denied)
        let granted = FakeRecordingEngine(permission: .granted)
        #expect(await granted.requestPermission())
    }

    @Test func theDevicesAreWhatWasGiven() {
        let usb = AudioInputDevice(id: "usb", name: "USB Microphone")

        #expect(FakeRecordingEngine().availableDevices().map(\.name) == ["MacBook Pro Microphone"])
        #expect(FakeRecordingEngine(devices: [usb]).availableDevices() == [usb])
    }

    @Test func simulatedEventsReachTheHooks() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let engine = FakeRecordingEngine()
        var interruptions: [RecordingError] = []
        var deviceChanges = 0
        engine.onInterruption = { interruptions.append($0) }
        engine.onDevicesChanged = { deviceChanges += 1 }
        try await engine.start(deviceID: nil, format: .wav, to: directory.url.appendingPathComponent("take.wav"))

        engine.simulateDevicesChanged()
        engine.simulateInterruption()
        engine.simulateInterruption(.couldNotSave)

        #expect(deviceChanges == 1)
        #expect(interruptions == [.interrupted, .couldNotSave])
        #expect(!engine.isRecording)
    }
}
