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

    /// A smoke test: the devices are listed and the call returns. What it lists is the machine's business, and a machine
    /// with no input device, a build server for one, lists none, so then nothing is checked. Wherever a device is
    /// listed, it has a name and an id of its own.
    @Test func smokeTestTheDevicesListedHaveANameAndAUniqueId() {
        let devices = CaptureRecordingEngine().availableDevices()
        #expect(devices.allSatisfy { !$0.id.isEmpty && !$0.name.isEmpty })
        #expect(Set(devices.map(\.id)).count == devices.count)
    }

    /// A smoke test: the permission is read from the system and the call returns. It checks no answer, because which
    /// of the three it is belongs to the machine: it is the permission of the program that runs the tests. Reading it
    /// never asks.
    @Test func smokeTestThePermissionIsReadWithoutAsking() {
        _ = CaptureRecordingEngine().permission
    }
}
