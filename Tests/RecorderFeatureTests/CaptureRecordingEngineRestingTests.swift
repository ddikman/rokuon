import Testing

@testable import RecorderFeature

/// The live engine at rest: made, read and asked to stop, and nothing more.
///
/// These tests never call `start` or `requestPermission`, not even for the paths that fail. The permission is the
/// one of the program that runs the tests, which on a developer's machine is often already allowed, and then `start`
/// would open the microphone and record. Reading the permission and listing the devices are safe: neither can ask.
struct CaptureRecordingEngineRestingTests {
    @Test func aNewEngineShowsNoLevel() {
        #expect(CaptureRecordingEngine().level == 0)
    }

    @Test func stoppingWhenNothingRecordsDoesNothing() async throws {
        let engine = CaptureRecordingEngine()
        var interruptions: [RecordingError] = []
        engine.onInterruption = { interruptions.append($0) }

        try await engine.stop()

        #expect(interruptions.isEmpty)
        #expect(engine.level == 0)
    }

    @Test func theDevicesListedHaveANameAndAUniqueId() {
        let devices = CaptureRecordingEngine().availableDevices()
        #expect(devices.allSatisfy { !$0.id.isEmpty && !$0.name.isEmpty })
        #expect(Set(devices.map(\.id)).count == devices.count)
    }

    /// The system's own answer, mapped. Whatever it is on the machine that runs the test, reading it does not ask.
    @Test func thePermissionIsReadFromTheSystemWithoutAsking() {
        let permission = CaptureRecordingEngine().permission
        #expect([MicrophonePermission.undetermined, .granted, .denied].contains(permission))
    }
}
