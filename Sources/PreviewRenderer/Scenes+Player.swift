import DesignSystem
import PlayerFeature
import SwiftUI

/// The scenes of `PlayerFeature`: the header above the transport buttons, as they sit in the window, in the states a
/// person sees. The window's own padding is stood in for by the scene's.
enum PlayerScenes {
    private static let size = CGSize(width: 400, height: 260)

    static var all: [PreviewScene] {
        [
            scene("player-playing", model: .preview(), canGoPrevious: true, canGoNext: true),
            scene("player-idle", model: .preview(status: .idle), canGoPrevious: false, canGoNext: false),
            scene(
                "player-error",
                model: .preview(status: .idle, errorMessage: "Couldn't play stole-money.mp3."),
                canGoPrevious: true,
                canGoNext: true,
            ),
        ]
    }

    private static func scene(
        _ name: String,
        model: @autoclosure @escaping () -> PlayerModel,
        canGoPrevious: Bool,
        canGoNext: Bool,
    ) -> PreviewScene {
        PreviewScene(
            name: name,
            size: size,
            view: {
                AnyView(PlayerScene(model: model(), canGoPrevious: canGoPrevious, canGoNext: canGoNext))
            },
        )
    }
}

/// The now-playing header with the transport buttons under it.
private struct PlayerScene: View {
    let model: PlayerModel
    let canGoPrevious: Bool
    let canGoNext: Bool

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            NowPlayingView(model: model)
            TransportControls(
                model: model,
                canGoPrevious: canGoPrevious,
                canGoNext: canGoNext,
                onPlayPause: {},
                onPrevious: {},
                onNext: {},
            )
        }
        .padding(.horizontal, Theme.Spacing.xl)
        .padding(.vertical, Theme.Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
