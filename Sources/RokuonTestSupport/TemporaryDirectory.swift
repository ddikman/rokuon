import Foundation

/// A new, empty folder with a unique name under the system temporary directory, for tests that touch the file system.
///
/// Make one per test and remove it when the test ends: `defer { directory.remove() }`.
public struct TemporaryDirectory: Sendable {
    public let url: URL

    public init() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("rokuon-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        self.url = url
    }

    /// Deletes the folder and everything in it. Calling it again, or after the folder is gone, does nothing.
    public func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
