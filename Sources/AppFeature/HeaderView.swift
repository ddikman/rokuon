import DesignSystem
import PlayerFeature
import RecorderFeature
import SwiftUI

/// The top of the window, drawn as one unit over the grid: the title strip, what the player or the recorder is doing,
/// and the row of controls. The window is moved by dragging any part of it that is not a control.
struct HeaderView: View {
    /// The height of the title strip. The hidden title bar leaves the traffic lights floating over the content, and
    /// this clears them.
    static let titleStripHeight: CGFloat = 38

    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            TitleStrip()
            VStack(spacing: Theme.Spacing.m) {
                status
                if let message = model.recorder.errorMessage {
                    InlineNotice(message, actionTitle: "Dismiss") {
                        model.recorder.dismissError()
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if !showsRecordingPanel {
                    TransportRow(model: model)
                }
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.bottom, Theme.Spacing.l)
        }
        .frame(maxWidth: .infinity)
        .background { GridBackground() }
        // Without a shape, the gaps between the texts and controls would not take part in the drag.
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
        // So that a drag works on a window that is not in front, as the title bar of any window does.
        .allowsWindowActivationEvents()
    }

    /// Recording takes the place of the player, with a Stop of its own.
    private var showsRecordingPanel: Bool {
        model.recorder.status == .recording || model.recorder.status == .finishing
    }

    @ViewBuilder private var status: some View {
        if showsRecordingPanel {
            RecordingPanel(model: model.recorder) {
                Task { await model.toggleRecording() }
            }
        } else {
            VStack(spacing: Theme.Spacing.m) {
                MicrophoneAccessNotice(model: model.recorder)
                    // Without this the notice is squeezed to the height of one line in a stack that has no spare room.
                    .fixedSize(horizontal: false, vertical: true)
                NowPlayingView(model: model.player)
            }
        }
    }
}

/// The strip across the top: room for the traffic lights on the left, and the name of the app on the right.
private struct TitleStrip: View {
    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Spacer(minLength: 0)
            PixelGlyph(PixelArt.mark, cell: 5, color: Theme.Palette.accent)
            Text("録音")
                .rokuonText(.bodyStrong)
            SectionLabel("ROKUON")
        }
        .padding(.horizontal, Theme.Spacing.l)
        .frame(height: HeaderView.titleStripHeight)
        // The window is called Rokuon already, and the strip is only a signature.
        .accessibilityHidden(true)
    }
}

/// Previous, play and next in the middle, and the record button at the trailing edge.
private struct TransportRow: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            // An invisible copy of the record button on the other side keeps the transport in the middle of the window.
            RecordButton(model: model.recorder, action: {})
                .hidden()
            Spacer(minLength: Theme.Spacing.m)
            TransportControls(
                model: model.player,
                canGoPrevious: model.canGoPrevious,
                canGoNext: model.canGoNext,
                // Play is dim when there is nothing to play. Previous and Next have their own reasons to be dim as well.
                isEnabled: model.canPlayPause,
                onPlayPause: { model.playPause() },
                onPrevious: { model.previous() },
                onNext: { model.next() },
            )
            Spacer(minLength: Theme.Spacing.m)
            RecordButton(model: model.recorder) {
                Task { await model.toggleRecording() }
            }
        }
    }
}
