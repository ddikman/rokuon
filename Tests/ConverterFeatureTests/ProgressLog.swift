import Foundation
import os

/// What the engine reported through `progress`. The engine calls `progress` from its own thread, so the log is safe to
/// fill from any thread.
nonisolated final class ProgressLog: Sendable {
    private struct State {
        var values: [Double] = []
        var callsOnTheMainThread = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func record(_ value: Double) {
        let isMainThread = Thread.isMainThread
        state.withLock {
            $0.values.append(value)
            if isMainThread {
                $0.callsOnTheMainThread += 1
            }
        }
    }

    var values: [Double] { state.withLock { $0.values } }
    var callsOnTheMainThread: Int { state.withLock { $0.callsOnTheMainThread } }
}
