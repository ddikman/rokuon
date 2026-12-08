import DesignSystem
import RecorderFeature
import SwiftUI

/// The scenes of `RecorderFeature`. Each is built from `RecorderModel.preview`, so none opens a microphone.
enum RecorderScenes {
    static var all: [PreviewScene] {
        [
            scene("recorder-recording", width: 400, height: 220) {
                RecordingPanel(model: .preview(), onStop: {})
            },
            scene("recorder-clipping", width: 400, height: 220) {
                RecordingPanel(model: .preview(level: 1), onStop: {})
            },
            scene("recorder-permission-denied", width: 400, height: 140) {
                MicrophoneAccessNotice(model: .preview(status: .idle, needsMicrophoneAccess: true))
            },
            scene("recorder-options", width: 400, height: 60) {
                let model = RecorderModel.preview(status: .idle)
                HStack {
                    RecordingOptionsMenu(model: model)
                    Spacer()
                    RecordButton(model: model, action: {})
                }
            },
        ]
    }

    /// A scene of `width` by `height` points with the content inset by `Theme.Spacing.xl`, as it sits in the window.
    private static func scene<Content: View>(
        _ name: String,
        width: CGFloat,
        height: CGFloat,
        @ViewBuilder content: @escaping () -> Content,
    ) -> PreviewScene {
        PreviewScene(
            name: name,
            size: CGSize(width: width, height: height),
            view: { AnyView(content().padding(Theme.Spacing.xl)) },
        )
    }
}
