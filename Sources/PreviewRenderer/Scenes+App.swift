import AppFeature
import SwiftUI

/// The scenes of `AppFeature`: the whole window as `RootView` draws it, in each state, and at the smallest size the
/// window can be made. The traffic lights, the hover and press looks, the menus and the system's open panel are not
/// drawn by an offscreen window, so they have no scene.
///
/// A track that is loaded is shown paused, as in the spec's picture: a playing marker moves, and a picture of something
/// that moves never settles.
enum AppScenes {
    static var all: [PreviewScene] {
        [
            scene("app-empty", .empty),
            scene("app-playing", .playing),
            scene("app-default-app-offer", .defaultAppOffer),
            scene("app-recording", .recording),
            scene("app-converting", .converting),
            scene("app-microphone-denied", .microphoneDenied),
            // The smallest the window can be: 360 by 480 points.
            scene("app-playing-min", .playing, size: CGSize(width: 360, height: 480)),
            scene("app-default-app-offer-min", .defaultAppOffer, size: CGSize(width: 360, height: 480)),
        ]
    }

    private static func scene(
        _ name: String,
        _ state: AppModel.PreviewState,
        size: CGSize = CGSize(width: 400, height: 640),
    ) -> PreviewScene {
        PreviewScene(name: name, size: size, view: { AnyView(RootView(model: .preview(state))) })
    }
}
