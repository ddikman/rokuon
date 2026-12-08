import DesignSystem
import SwiftUI

/// What the record button shows and whether it can be pressed, for each status of the recorder.
struct RecordButtonLook: Equatable {
    let systemImage: String
    let label: String
    let kind: CircleIconButton.Kind
    let isEnabled: Bool

    init(status: RecorderModel.Status) {
        switch status {
        case .idle:
            self.init(systemImage: "circle.fill", label: "Start Recording", kind: .recordingOutline, isEnabled: true)
        case .starting:
            // Between the press and the recording a second press would do nothing, so the button waits.
            self.init(systemImage: "circle.fill", label: "Start Recording", kind: .recordingOutline, isEnabled: false)
        case .recording:
            self.init(systemImage: "stop.fill", label: "Stop Recording", kind: .recording, isEnabled: true)
        case .finishing:
            // It stays the button that was pressed to stop until the file is saved, so it does not flicker back.
            self.init(systemImage: "stop.fill", label: "Stop Recording", kind: .recording, isEnabled: false)
        }
    }

    private init(systemImage: String, label: String, kind: CircleIconButton.Kind, isEnabled: Bool) {
        self.systemImage = systemImage
        self.label = label
        self.kind = kind
        self.isEnabled = isEnabled
    }
}

/// The round button that starts and stops a recording: a ring holding a coral dot, and a solid coral stop button
/// while recording. What it does is up to `action`, so that the app decides how to run the model's `toggle()`.
public struct RecordButton: View {
    private let model: RecorderModel
    private let action: () -> Void

    public init(model: RecorderModel, action: @escaping () -> Void) {
        self.model = model
        self.action = action
    }

    public var body: some View {
        let look = RecordButtonLook(status: model.status)
        CircleIconButton(systemImage: look.systemImage, label: look.label, kind: look.kind, action: action)
            .disabled(!look.isEnabled)
    }
}
