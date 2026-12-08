import DesignSystem
import SwiftUI

/// Tells the person that the app cannot record until the microphone is allowed, with a button that opens the
/// Microphone page of System Settings. It shows only while the model says access is needed, so it can sit in the layout
/// all the time.
public struct MicrophoneAccessNotice: View {
    private let model: RecorderModel

    public init(model: RecorderModel) {
        self.model = model
    }

    public var body: some View {
        if model.needsMicrophoneAccess {
            InlineNotice("Rokuon needs microphone access to record.", actionTitle: "Open System Settings") {
                model.openMicrophoneSettings()
            }
        }
    }
}
