import DesignSystem
import SwiftUI

/// Previous, play or pause, and next: three round buttons in a row, taking only the width they need, so the window can
/// place the row beside the record button.
///
/// The view only reports clicks. What each one does, such as going back only when the track is near its start, is
/// decided by whoever places it. It binds no key: the keys are the app's business, in its menus and on its list, and
/// not this view's.
public struct TransportControls: View {
    private let model: PlayerModel
    private let canGoPrevious: Bool
    private let canGoNext: Bool
    private let isEnabled: Bool
    private let onPlayPause: () -> Void
    private let onPrevious: () -> Void
    private let onNext: () -> Void

    /// - Parameters:
    ///   - canGoPrevious: Whether there is a track to go back to. Previous also restarts the current one, so this is
    ///     the owner's to say.
    ///   - isEnabled: `false` greys out all three, for example while a recording is made.
    public init(
        model: PlayerModel,
        canGoPrevious: Bool,
        canGoNext: Bool,
        isEnabled: Bool = true,
        onPlayPause: @escaping () -> Void,
        onPrevious: @escaping () -> Void,
        onNext: @escaping () -> Void,
    ) {
        self.model = model
        self.canGoPrevious = canGoPrevious
        self.canGoNext = canGoNext
        self.isEnabled = isEnabled
        self.onPlayPause = onPlayPause
        self.onPrevious = onPrevious
        self.onNext = onNext
    }

    public var body: some View {
        let isPlaying = model.status == .playing
        HStack(spacing: Theme.Spacing.xl) {
            CircleIconButton(systemImage: "backward.fill", label: "Previous", action: onPrevious)
                .disabled(!isEnabled || !canGoPrevious)
            CircleIconButton(
                systemImage: isPlaying ? "pause.fill" : "play.fill",
                label: isPlaying ? "Pause" : "Play",
                size: .large,
                kind: .accent,
                action: onPlayPause,
            )
            .disabled(!isEnabled)
            CircleIconButton(systemImage: "forward.fill", label: "Next", action: onNext)
                .disabled(!isEnabled || !canGoNext)
        }
    }
}
