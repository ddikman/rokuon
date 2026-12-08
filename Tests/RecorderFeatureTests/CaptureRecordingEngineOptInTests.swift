import Foundation
import RokuonCore
import RokuonTestSupport
import Testing

@testable import RecorderFeature

/// The one test that uses the real microphone. It is skipped unless `ROKUON_MIC_TESTS=1` is set in the environment,
/// and it is for a person to run, not for a script or an agent: it may show the system's microphone prompt, and it
/// records one second of whatever the microphone hears.
///
///     ROKUON_MIC_TESTS=1 swift test --filter CaptureRecordingEngineOptInTests
struct CaptureRecordingEngineOptInTests {
    private nonisolated static let isEnabled = ProcessInfo.processInfo.environment["ROKUON_MIC_TESTS"] == "1"

    @Test(.enabled(if: CaptureRecordingEngineOptInTests.isEnabled), .timeLimit(.minutes(1)))
    func recordsOneSecond() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let engine = CaptureRecordingEngine()
        guard await engine.requestPermission() else {
            Issue.record("The microphone was not allowed, so nothing could be recorded.")
            return
        }
        let url = directory.url.appendingPathComponent("one second.wav")

        try await engine.start(deviceID: nil, format: .wav, to: url)
        try await Task.sleep(for: .seconds(1))
        let levelWhileRecording = engine.level
        try await engine.stop()

        #expect((0...1).contains(levelWhileRecording))
        #expect(engine.level == 0)
        let info = try AudioFileInfo.load(from: url)
        #expect((0.5...2).contains(info.duration))
    }
}
