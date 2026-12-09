import AppKit
import Foundation

/// The part of the app that only the system can reach: the files Finder opens with it, and the question whether it may
/// quit. It holds no state of its own beyond waiting for the model.
///
/// It is the one place files arrive, because it receives all the files of one open in one call. `.onOpenURL` is not used
/// anywhere: while it is attached the system gives this delegate an empty list instead.
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    /// Files that arrived before the model did.
    private var pendingOpens = PendingOpens()

    /// Answers the system's question whether the app may quit once the model is ready. Replaced by tests: the real
    /// answer would end the process that runs them.
    var replyToTermination: (Bool) -> Void = { NSApplication.shared.reply(toApplicationShouldTerminate: $0) }
    /// Preparing the model for quitting, from the moment the system asked until it has been answered. Internal so that a
    /// test can wait for it.
    private(set) var terminationTask: Task<Void, Never>?

    public override init() {
        super.init()
    }

    /// Gives the delegate the model, and passes it the files that arrived before it. They are handled like any file
    /// Finder opens: `AppModel.openFromFinder(_:)` adds them, plays the first, and brings the offer to make Rokuon the
    /// default app for their formats.
    func attach(_ model: AppModel) {
        self.model = model
        let urls = pendingOpens.drain()
        if !urls.isEmpty {
            model.openFromFinder(urls)
        }
    }

    /// Finder's Open With, a double-click, and a drop on the Dock icon. On a cold launch this comes before the window,
    /// and so the model, exists, so the files wait. Once there is a model they go to `AppModel.openFromFinder(_:)`,
    /// which adds them, plays the first, and brings the offer to make Rokuon the default app for their formats.
    public func application(_ application: NSApplication, open urls: [URL]) {
        // Nothing that is added once the app is quitting would be written.
        guard terminationTask == nil else { return }
        guard let model else {
            pendingOpens.add(urls)
            return
        }
        model.openFromFinder(urls)
    }

    /// Closing the window quits, and a recording that is running is saved first, as it is when quitting any other way.
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Quits at once when there is no model, which is before the window has appeared. Otherwise it asks the system to
    /// wait, gets the model ready, and answers exactly once, however many times it is asked.
    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model else { return .terminateNow }
        if terminationTask == nil {
            terminationTask = Task {
                await model.prepareForTermination()
                replyToTermination(true)
            }
        }
        return .terminateLater
    }
}
