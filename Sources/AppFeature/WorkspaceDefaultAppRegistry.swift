import AppKit
import Foundation
import UniformTypeIdentifiers

/// The registry over macOS: it asks LaunchServices, through `NSWorkspace`, which app opens a format, and it changes the
/// answer. That is the person's real settings, so only `DefaultAppOffers.live()` makes one, and only `AppModel.live()`
/// calls that. A test or a preview that made one would change which app opens files on the machine that runs it; they
/// use `FakeDefaultAppRegistry` instead.
nonisolated struct WorkspaceDefaultAppRegistry: DefaultAppRegistry {
    /// The copy of Rokuon that is running: the app `makeDefault(for:)` names to macOS.
    let appURL: URL
    /// What every copy of Rokuon is called, which is how `isDefault(for:)` knows one among the apps. `nil` when the
    /// running code has no bundle identifier, and then nothing is the default.
    let bundleIdentifier: String?

    /// Whether the app that opens files of `type` is Rokuon, any copy of it: apps are told apart by bundle identifier,
    /// not by where they are.
    func isDefault(for type: UTType) async -> Bool {
        await Self.opensByDefault(type, bundleIdentifier: bundleIdentifier)
    }

    /// Changes the person's real settings: this copy of Rokuon becomes the app that opens files of `type`. macOS may
    /// ask the person to confirm first, and the call then waits for the answer, which may never come.
    func makeDefault(for type: UTType) async throws {
        try await NSWorkspace.shared.setDefaultApplication(at: appURL, toOpen: type)
    }

    // MARK: Looking up

    /// Awaited from the main actor this would run on the main actor, because a `nonisolated async` function runs on
    /// its caller's actor, and asking LaunchServices takes as long as it takes. The lookup is therefore here, and
    /// `@concurrent`.
    @concurrent
    private static func opensByDefault(_ type: UTType, bundleIdentifier: String?) async -> Bool {
        guard let defaultApp = NSWorkspace.shared.urlForApplication(toOpen: type) else {
            return false
        }
        let defaultIdentifier = Bundle(url: defaultApp)?.bundleIdentifier
        return isRokuon(defaultAppIdentifier: defaultIdentifier, rokuonIdentifier: bundleIdentifier)
    }

    // MARK: Deciding

    /// Whether the app that opens a format is Rokuon, any copy of it: apps are told apart by bundle identifier, not by
    /// where they are. Without an identifier on either side there is no match, because two apps that have none would
    /// otherwise count as the same one.
    static func isRokuon(defaultAppIdentifier: String?, rokuonIdentifier: String?) -> Bool {
        guard let defaultAppIdentifier, let rokuonIdentifier else { return false }
        return defaultAppIdentifier == rokuonIdentifier
    }
}
