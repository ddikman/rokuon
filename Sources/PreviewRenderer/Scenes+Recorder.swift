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
                optionsFooter(deviceID: nil)
            },
            // A microphone name that does not fit the room it is given: the name is cut short, and the chevron and the
            // record button stay whole.
            scene("recorder-options-narrow", width: 220, height: 60) {
                optionsFooter(deviceID: "built-in")
            },
        ]
    }

    /// The options menu at the left and the record button at the right, as the window's footer has them, with the
    /// microphone `deviceID` chosen, or System Default for `nil`. The preview model's one microphone is `built-in`,
    /// the MacBook Pro Microphone.
    private static func optionsFooter(deviceID: String?) -> some View {
        let model = RecorderModel.preview(status: .idle)
        model.selectedDeviceID = deviceID
        return HStack {
            RecordingOptionsMenu(model: model)
            Spacer()
            RecordButton(model: model, action: {})
        }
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
