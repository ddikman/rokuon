import Foundation

/// File-open events that arrive before there is a model to take them. On a cold launch from Finder the system calls the
/// delegate with the files before the window, and so the model, exists; the delegate keeps them here until it has one.
public nonisolated struct PendingOpens: Sendable {
    private var urls: [URL] = []

    public init() {}

    /// Keeps `urls` after everything added before them.
    public mutating func add(_ urls: [URL]) {
        self.urls.append(contentsOf: urls)
    }

    /// Everything added since the last drain, in the order it was added, and leaves the buffer empty.
    public mutating func drain() -> [URL] {
        defer { urls = [] }
        return urls
    }
}
