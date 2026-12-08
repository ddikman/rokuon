import DesignSystem
import SwiftUI

/// The app's one window: its chrome, the model it shows, and the menus.
///
/// `@main` owns the delegate, because `@NSApplicationDelegateAdaptor` only works there, and hands it in. The scene hands
/// the delegate the model once the window has appeared, so that files Finder opened before that are played.
public struct RokuonScene: Scene {
    private let appDelegate: AppDelegate
    @State private var model = AppModel.live()

    public init(appDelegate: AppDelegate) {
        Fonts.registerIfNeeded()
        self.appDelegate = appDelegate
    }

    public var body: some Scene {
        Window("Rokuon", id: "main") {
            RootView(model: model)
                // The hidden title bar still adds 32 pt to the window's minimum height, so a 480 pt window asks for 448.
                .frame(minWidth: 360, minHeight: 480 - 32)
                .containerBackground(Theme.Palette.background, for: .window)
                // Always dark, and so are the popovers and menus that belong to the window.
                .preferredColorScheme(.dark)
                .onAppear {
                    appDelegate.attach(model)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 400, height: 640)
        .windowResizability(.contentMinSize)
        .commands {
            RokuonCommands(model: model)
        }
    }
}
