import DesignSystem
import RokuonCore
import SwiftUI

/// The header above the transport: the name of the file that plays, its format, a scrub bar with the time reached and
/// the time left, and a notice when a file could not be played.
///
/// It adds no padding of its own and takes the width it is given, so the window lines it up with the rest of the header.
public struct NowPlayingView: View {
    private let model: PlayerModel

    public init(model: PlayerModel) {
        self.model = model
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                title
                metaLine
            }
            VStack(spacing: Theme.Spacing.xxs) {
                scrubBar
                times
            }
            if let message = model.errorMessage {
                // The notice stacks its button under the message when they do not fit side by side. Without this, a
                // header that is too short squeezes the box below its content instead of overflowing.
                InlineNotice(message, actionTitle: "Dismiss") {
                    model.dismissError()
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: some View {
        Text(model.isActive ? model.title : "Nothing playing")
            .rokuonText(.title, color: model.isActive ? Theme.Palette.textPrimary : Theme.Palette.textMuted)
            .lineLimit(1)
            .truncationMode(.middle)
    }

    /// `MP3 · 44.1 kHz · Stereo`. Without a header, which is the case for a moment after a file starts, the line is
    /// blank but keeps its height, so the controls below do not move when a file starts or stops. A blank line is
    /// nothing for VoiceOver to stop at.
    private var metaLine: some View {
        Text(model.info?.summary ?? " ")
            .rokuonText(.caption, color: Theme.Palette.textMuted)
            .lineLimit(1)
            .accessibilityHidden(model.info == nil)
    }

    private var scrubBar: some View {
        ScrubBar(
            progress: model.progress,
            valueText: "\(TimeFormat.clock(model.currentTime)) of \(TimeFormat.clock(model.duration))",
            onSeek: { model.seek(toFraction: $0) },
        )
        .disabled(!model.isActive)
    }

    /// The scrub bar says both times to VoiceOver, so these only have to be seen.
    private var times: some View {
        HStack {
            Text(TimeFormat.clock(model.currentTime))
            Spacer(minLength: Theme.Spacing.s)
            Text(TimeFormat.remaining(model.remaining))
        }
        .rokuonText(.mono, color: Theme.Palette.textMuted)
        .accessibilityHidden(true)
    }
}
