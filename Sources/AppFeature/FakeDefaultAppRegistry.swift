import Foundation
import UniformTypeIdentifiers
import os

/// A registry that changes nothing in macOS, for tests, previews and the app's own tests. It keeps its own list of the
/// types Rokuon opens, and a request that succeeds adds to it, as it would to the person's settings.
///
/// A test can make the request for a type fail (`failingTypes`), or leave it waiting for an answer, as macOS's
/// confirmation can be left unanswered (`heldTypes`). `waitForRequests(_:)` says when requests have arrived, so a test
/// never has to sleep.
///
/// Every access to its state goes through one lock, so it can be used from any thread.
public nonisolated final class FakeDefaultAppRegistry: DefaultAppRegistry, Sendable {
    /// What a request for a type in `failingTypes` throws.
    public nonisolated struct Failure: Error, Equatable, Sendable {
        public init() {}
    }

    private nonisolated struct Arrival {
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private nonisolated struct State {
        var defaultTypes: Set<String>
        var failingTypes: Set<String> = []
        var heldTypes: Set<String> = []
        var requests: [String] = []
        var holds: [CheckedContinuation<Void, Never>] = []
        var arrivals: [Arrival] = []
    }

    private let state: OSAllocatedUnfairLock<State>

    /// - Parameter defaultTypes: The identifiers of the types whose default app is Rokuon to begin with.
    public init(defaultTypes: Set<String> = []) {
        state = OSAllocatedUnfairLock(initialState: State(defaultTypes: defaultTypes))
    }

    /// The identifiers of the types whose default app is Rokuon. A request that succeeds adds its type.
    public var defaultTypes: Set<String> {
        get { state.withLock { $0.defaultTypes } }
        set { state.withLock { $0.defaultTypes = newValue } }
    }

    /// The identifiers of the types whose request fails: it throws `Failure` once it has been let through.
    public var failingTypes: Set<String> {
        get { state.withLock { $0.failingTypes } }
        set { state.withLock { $0.failingTypes = newValue } }
    }

    /// The identifiers of the types whose request waits for `answerHeld()` before it goes on, like a confirmation that
    /// nobody answers. A request for a type that is in `failingTypes` too fails once it is answered.
    public var heldTypes: Set<String> {
        get { state.withLock { $0.heldTypes } }
        set { state.withLock { $0.heldTypes = newValue } }
    }

    /// The identifier of the type of every call to `makeDefault`, in the order the calls arrived.
    public var requests: [String] {
        state.withLock { $0.requests }
    }

    /// Lets every request that is held go on, as the person's answer to the confirmation does. Requests that arrive
    /// later for a held type wait again.
    public func answerHeld() {
        let released = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            let waiting = state.holds
            state.holds.removeAll()
            return waiting
        }
        for continuation in released {
            continuation.resume()
        }
    }

    /// Returns once `makeDefault` has been called `count` times. A call that is held has arrived, and is waiting, by the
    /// time this returns, so a test can look at the model and then `answerHeld()` without a race and without sleeping.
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

    public func isDefault(for type: UTType) async -> Bool {
        defaultTypes.contains(type.identifier)
    }

    public func makeDefault(for type: UTType) async throws {
        let identifier = type.identifier
        await arrive(identifier)

        if failingTypes.contains(identifier) {
            throw Failure()
        }
        state.withLock { _ = $0.defaultTypes.insert(identifier) }
    }

    /// Records the request, wakes whoever waits for it, and holds the call if its type is held. The request, the wake-up
    /// and the hold happen under one lock, so a call that has been counted is already waiting.
    private func arrive(_ identifier: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let outcome = state.withLock { state -> (arrived: [CheckedContinuation<Void, Never>], held: Bool) in
                state.requests.append(identifier)
                let count = state.requests.count
                let ready = state.arrivals.filter { $0.count <= count }
                state.arrivals.removeAll { $0.count <= count }
                let held = state.heldTypes.contains(identifier)
                if held {
                    state.holds.append(continuation)
                }
                return (ready.map(\.continuation), held)
            }
            for waiter in outcome.arrived {
                waiter.resume()
            }
            if !outcome.held {
                continuation.resume()
            }
        }
    }
}
