/// Runs async operations one at a time, in the order they were asked for.
///
/// Each of the capture engine's `start` and `stop` runs through one of these. They wait while the capture session
/// does its slow work, and a main-actor function that waits lets other calls in; without a line, a `stop` could begin
/// while a `start` was still opening the microphone, and two blocking calls to the session would overlap.
final class SerialOperations {
    private var isRunning = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    /// Callers of `waitUntilQueued`, and how long a line each of them is waiting for.
    private var watchers: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    /// How many operations are queued behind the one that is running.
    var waitingCount: Int {
        waiters.count
    }

    /// Returns once at least `count` operations are queued behind the one that is running, and at once if they are.
    /// It is for tests that need calls to stand in the line in a given order, and know when they do.
    func waitUntilQueued(_ count: Int) async {
        guard waiters.count < count else { return }
        await withCheckedContinuation { watchers.append((count: count, continuation: $0)) }
    }

    /// Runs `operation` when every operation asked for before it has finished, whether those returned or threw.
    func run<T>(_ operation: () async throws -> T) async rethrows -> T {
        await acquire()
        defer { release() }
        return try await operation()
    }

    private func acquire() async {
        guard isRunning else {
            isRunning = true
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
            resumeWatchers()
        }
    }

    /// Lets the callers of `waitUntilQueued` go whose line is long enough now.
    private func resumeWatchers() {
        let ready = watchers.filter { waiters.count >= $0.count }
        watchers.removeAll { waiters.count >= $0.count }
        for watcher in ready {
            watcher.continuation.resume()
        }
    }

    /// Hands the line to the next in it, which keeps `isRunning` set, or frees it when nobody waits.
    private func release() {
        if waiters.isEmpty {
            isRunning = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}
