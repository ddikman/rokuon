import DesignSystem
import LibraryFeature
import RecorderFeature
import SwiftUI

/// The line under the list: how much is in it on the left, and the microphone and format of the next recording on the
/// right.
struct FooterView: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            LibrarySummaryLabel(store: model.library)
                // The menu gives way when the two do not fit: a device name can be long, the summary is short.
                .fixedSize()
            Spacer(minLength: Theme.Spacing.m)
            RecordingOptionsMenu(model: model.recorder)
        }
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.vertical, Theme.Spacing.m)
    }
}
