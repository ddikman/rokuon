import Foundation
import os

/// An engine that converts nothing, for tests, previews and the app's own tests. A successful call writes a small
/// placeholder file at the destination, so what the model does with names and folders can be seen on disk.
///
/// It keeps the engine's promises: a file that is already at the destination is never touched, a task that is
/// cancelled ends with `CancellationError`, and the last progress report of a successful call is exactly 1.
///
/// Every access to its state goes through one lock, so it can be used from any thread.
public nonisolated final class FakeConversionEngine: ConversionEngine, @unchecked Sendable {
    /// One call to `convert`, as it arrived.
    public nonisolated struct Request: Equatable, Sendable {
        public let source: URL
        public let format: ConversionFormat
        public let destination: URL
    }

    private nonisolated struct Hold {
        let id: Int
        let continuation: CheckedContinuation<Void, any Error>
    }

    private nonisolated struct Arrival {
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private nonisolated struct State {
        var failingSources: Set<URL> = []
        var holdsUntilReleased = false
        var requests: [Request] = []
        var holds: [Hold] = []
        var arrivals: [Arrival] = []
        var lastHoldID = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    public init() {}

    /// The sources that fail: converting one of these throws `ConversionError.unreadableSource` with its file name.
    public var failingSources: Set<URL> {
        get { state.withLock { $0.failingSources } }
        set { state.withLock { $0.failingSources = newValue } }
    }

    /// When `true`, each `convert` waits until `release()` lets it finish. Setting it back to `false` lets every
    /// conversion that is waiting finish, and holds none after that.
    public var holdsUntilReleased: Bool {
        get { state.withLock { $0.holdsUntilReleased } }
        set {
            let released = state.withLock { state -> [Hold] in
                state.holdsUntilReleased = newValue
                guard !newValue else { return [] }
                let waiting = state.holds
                state.holds.removeAll()
                return waiting
            }
            for hold in released {
                hold.continuation.resume()
            }
        }
    }

    /// Every call that was not cancelled before it began, in the order the calls arrived.
    public var requests: [Request] {
        state.withLock { $0.requests }
    }

    /// Lets the conversion that has waited longest finish. Nothing happens when none is waiting.
    public func release() {
        let hold = state.withLock { state -> Hold? in
            state.holds.isEmpty ? nil : state.holds.removeFirst()
        }
        hold?.continuation.resume()
    }

    /// Returns once `convert` has been called `count` times. A call that is held has arrived, and is waiting, by the
    /// time this returns, so a test can look at the model and then `release()` it without a race and without sleeping.
    public func waitForRequests(_ count: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let alreadyThere = state.withLock { state -> Bool in
                if state.requests.count >= count { return true }
                state.arrivals.append(Arrival(count: count, continuation: continuation))
                return false
            }
            if alreadyThere {
                continuation.resume()
            }
        }
    }

    public func convert(
        _ source: URL,
        to format: ConversionFormat,
        destination: URL,
        progress: @escaping @Sendable (Double) -> Void,
    ) async throws {
        try Task.checkCancellation()
        let request = Request(source: source, format: format, destination: destination)
        try await arrive(request)

        try Task.checkCancellation()
        if failingSources.contains(source) {
            throw ConversionError.unreadableSource(source.lastPathComponent)
        }
        try writePlaceholder(at: destination)
        progress(1)
    }

    // MARK: Arriving, holding and cancelling

    /// Records the request, wakes whoever waits for it, and holds the call if it is to be held. The request, the wake-up
    /// and the hold happen under one lock, so a call that has been counted is already waiting.
    private func arrive(_ request: Request) async throws {
        let id = state.withLock { state -> Int in
            state.lastHoldID += 1
            return state.lastHoldID
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let outcome = state.withLock { state -> (arrived: [CheckedContinuation<Void, Never>], held: Bool) in
                    state.requests.append(request)
                    let count = state.requests.count
                    let ready = state.arrivals.filter { $0.count <= count }
                    state.arrivals.removeAll { $0.count <= count }
                    let held = state.holdsUntilReleased
                    if held {
                        state.holds.append(Hold(id: id, continuation: continuation))
                    }
                    return (ready.map(\.continuation), held)
                }
                for waiter in outcome.arrived {
                    waiter.resume()
                }
                if !outcome.held {
                    continuation.resume()
                } else if Task.isCancelled {
                    // Cancelled before the hold was in place: the handler below found nothing to end.
                    endHold(id)
                }
            }
        } onCancel: {
            endHold(id)
        }
    }

    /// Ends the hold with `CancellationError`, unless a release got to it first.
    private func endHold(_ id: Int) {
        let hold = state.withLock { state -> Hold? in
            guard let index = state.holds.firstIndex(where: { $0.id == id }) else { return nil }
            return state.holds.remove(at: index)
        }
        hold?.continuation.resume(throwing: CancellationError())
    }

    private func writePlaceholder(at destination: URL) throws {
        do {
            try Data("Placeholder written by FakeConversionEngine.\n".utf8)
                .write(
                    to: destination,
                    options: .withoutOverwriting,
                )
        } catch {
            throw ConversionError.writeFailed(destination.lastPathComponent)
        }
    }
}
