import SwiftUI

/// The app's single window: hidden title bar, always dark, 400×640 by default and 360×480 at the smallest.
///
/// The content is a placeholder until the features are composed here. The window chrome below is proven and
/// should stay as it is when the content is replaced.
public struct RokuonScene: Scene {
    // Placeholder `#0A0A04` (the spec's `background` token). DesignSystem has no tokens yet; once it has,
    // replace this with `Theme.Palette.background` instead of keeping a literal colour in feature code.
    private static let background = Color(red: 0x0A / 255, green: 0x0A / 255, blue: 0x04 / 255)

    public init() {}

    public var body: some Scene {
        Window("Rokuon", id: "main") {
            Text("Rokuon")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // With `.hiddenTitleBar` SwiftUI still adds the title-bar inset to the window's minimum height, so a
                // 480 pt minimum is `minHeight: 480 - 32`. Measured: 32 pt in the Xcode-built app, which links a
                // current SDK (27.2 when this was measured). A host linked against an older SDK, such as a bare
                // `swift build` binary, gets 28 pt.
                .frame(minWidth: 360, minHeight: 480 - 32)
                .containerBackground(Self.background, for: .window)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 400, height: 640)
        .windowResizability(.contentMinSize)
    }
}
