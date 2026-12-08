import AppFeature
import SwiftUI

@main
struct RokuonApp: App {
    // The adaptor only works here, in the `@main` struct. The scene gets the delegate so that it can hand it the model.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        RokuonScene(appDelegate: appDelegate)
    }
}
