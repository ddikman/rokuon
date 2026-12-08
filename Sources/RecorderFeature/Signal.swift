/// A value that arrives once, and that any number of callers can wait for, before it arrives or after.
///
/// The capture engine keeps two for each recording: one for "the recording has begun" and one for "the file is
/// closed". Only the first value sent counts, so a report that is repeated or late changes nothing.
final class Signal<Value: Sendable> {
    private enum State {
        case waiting([CheckedContinuation<Value, Never>])
        case sent(Value)
    }

    private var state = State.waiting([])

    /// How many callers are waiting for the value now.
    var waiterCount: Int {
        switch state {
        case .waiting(let waiters): waiters.count
        case .sent: 0
        }
    }

    var isSent: Bool {
        switch state {
        case .waiting: false
        case .sent: true
        }
    }

    /// Gives `value` to everyone waiting and to everyone who asks later. It does nothing if a value was sent already.
    func send(_ value: Value) {
        guard case .waiting(let waiters) = state else { return }
        state = .sent(value)
        for waiter in waiters {
            waiter.resume(returning: value)
        }
    }

    /// The value, at once if it was sent, and otherwise when it is.
    func wait() async -> Value {
        if case .sent(let value) = state {
            return value
        }
        return await withCheckedContinuation { continuation in
            switch state {
            case .waiting(let waiters): state = .waiting(waiters + [continuation])
            case .sent(let value): continuation.resume(returning: value)
            }
        }
    }
}
