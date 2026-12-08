import Foundation
import Testing

@testable import RecorderFeature

/// The test harness keeps what it stores in the preferences out of the person's own `~/Library/Preferences`.
struct RecorderModelHarnessTests {
    /// Only the harness's own folder is looked into: the test says where the suite's file is, and never goes to see
    /// what is, or is not, in the person's Preferences folder.
    @Test func thePreferencesSuiteKeepsItsFileInsideTheHarnessFolder() throws {
        let harness = try Harness(engine: FakeRecordingEngine(), storedDeviceID: "usb", storedFormat: "m4a")
        defer { harness.tearDown() }

        harness.defaults.synchronize()

        let folder = harness.preferencesDirectory.url
        let file = folder.appendingPathComponent("preferences.plist")
        #expect(harness.suiteName == folder.appendingPathComponent("preferences").path)
        #expect(FileManager.default.fileExists(atPath: file.path))
        let contents = try Data(contentsOf: file)
        let property = try PropertyListSerialization.propertyList(from: contents, format: nil)
        let stored = try #require(property as? [String: Any])
        #expect(stored["recorder.deviceID"] as? String == "usb")
        #expect(stored["recorder.format"] as? String == "m4a")
    }
}
