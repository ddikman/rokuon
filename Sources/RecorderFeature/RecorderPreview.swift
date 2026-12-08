import Foundation
import RokuonCore

public extension RecorderModel {
    /// The recorder in one of the states it is drawn in, built from fakes: a fake engine, a ticker that never ticks, a
    /// model that remembers nothing and one that opens nothing. Nothing in it starts, so it records no sound, writes no
    /// preferences, and opens neither the microphone nor System Settings.
    ///
    /// An idle recorder has no clock, no level and no file, so `elapsed`, `level` and `fileName` count only when the
    /// state has a recording in it. A `level` off the meter is kept on it.
    static func preview(
        status: Status = .recording,
        elapsed: TimeInterval = 12.4,
        level: Float = 0.6,
        fileName: String? = "Recording 2026-12-08 at 14.32.10.wav",
        needsMicrophoneAccess: Bool = false,
    ) -> RecorderModel {
        let model = RecorderModel(
            engine: FakeRecordingEngine(),
            ticker: ManualTicker(),
            directory: { FileManager.default.temporaryDirectory },
            defaults: nil,
            now: Date.init,
            openURL: { _ in },
        )
        let hasRecording = status != .idle
        model.setPreviewState(
            status: status,
            elapsed: hasRecording ? elapsed : 0,
            level: hasRecording ? level : 0,
            fileName: hasRecording ? fileName : nil,
            needsMicrophoneAccess: needsMicrophoneAccess,
        )
        return model
    }
}
