import Foundation
import UniformTypeIdentifiers

/// The seam over the system's choice of default app: which app opens the files of a type when they are double-clicked.
///
/// The live registry changes the person's real settings. Nothing in a test or a preview makes one: only
/// `DefaultAppOffers.live()` does, and only `AppModel.live()` calls that. Tests and previews use
/// `FakeDefaultAppRegistry`, which changes nothing.
public protocol DefaultAppRegistry: Sendable {
    /// Whether Rokuon, any copy of it, is the app that opens files of `type` when they are double-clicked.
    nonisolated func isDefault(for type: UTType) async -> Bool
    /// Makes this copy of Rokuon the default app for `type`. macOS may first ask the person to confirm, and the call
    /// returns only once they have answered, which may be never.
    nonisolated func makeDefault(for type: UTType) async throws
}
