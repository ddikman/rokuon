import DesignSystem
import SwiftUI

/// The scenes of `DesignSystem`.
enum DesignSystemScenes {
    static var all: [PreviewScene] {
        [
            PreviewScene(
                name: "design-system-gallery",
                size: CGSize(width: 800, height: 1400),
                view: { AnyView(DesignSystemGallery()) },
            )
        ]
    }
}
