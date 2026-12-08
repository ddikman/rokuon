import Testing

@testable import RecorderFeature

/// Notes what happened, in order, so a test can read the order back.
private final class Log {
    private(set) var entries: [String] = []

    func add(_ entry: String) {
        entries.append(entry)
    }
}

private struct Failure: Error {}

struct SerialOperationsTests {
    /// The engine's `start` and `stop` each wait here, so that two blocking calls to the session never overlap and
    /// the one asked for first goes first.
    @Test(.timeLimit(.minutes(1)))
    func oneOperationRunsAtATimeInTheOrderTheyWereAskedFor() async {
        let operations = SerialOperations()
        let log = Log()
        let holdFirst = Checkpoint()
        holdFirst.isGated = true
        let first = Task {
            await operations.run {
                log.add("first begins")
                await holdFirst.pass()
                log.add("first ends")
            }
        }
        await holdFirst.waitUntilReached()
        let second = Task {
            await operations.run {
                log.add("second begins")
                log.add("second ends")
            }
        }
        let third = Task {
            await operations.run { log.add("third") }
        }
        await operations.waitUntilQueued(2)

        #expect(log.entries == ["first begins"])
        holdFirst.release()
        await first.value
        await second.value
        await third.value

        #expect(log.entries == ["first begins", "first ends", "second begins", "second ends", "third"])
    }

    @Test func anOperationReturnsWhatItProduces() async {
        let operations = SerialOperations()
        let value = await operations.run { 42 }
        #expect(value == 42)
    }

    /// A call that fails must not leave the line blocked for the ones behind it.
    @Test func anOperationThatThrowsStillLetsTheNextOneRun() async throws {
        let operations = SerialOperations()
        await #expect(throws: Failure.self) {
            try await operations.run { throw Failure() }
        }

        let value = await operations.run { "after" }

        #expect(value == "after")
        #expect(operations.waitingCount == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func aLineThatEmptiesCanBeUsedAgain() async {
        let operations = SerialOperations()
        _ = await operations.run { 1 }
        let log = Log()
        await operations.run { log.add("again") }
        #expect(log.entries == ["again"])
    }

    // MARK: Knowing where in line

    /// Tests that need two calls to be queued in a given order wait for the line to be that long, and do not poll.
    @Test(.timeLimit(.minutes(1)))
    func waitingUntilQueuedReturnsOnceTheLineIsLongEnough() async {
        let operations = SerialOperations()
        let holdFirst = Checkpoint()
        holdFirst.isGated = true
        let first = Task { await operations.run { await holdFirst.pass() } }
        await holdFirst.waitUntilReached()
        let watcher = Task { () -> Int in
            await operations.waitUntilQueued(2)
            return operations.waitingCount
        }

        let second = Task { await operations.run {} }
        let third = Task { await operations.run {} }

        // It returned because two were queued, and not before.
        #expect(await watcher.value == 2)
        holdFirst.release()
        await first.value
        await second.value
        await third.value
    }

    @Test(.timeLimit(.minutes(1)))
    func waitingUntilQueuedReturnsAtOnceWhenTheLineIsLongEnoughAlready() async {
        let operations = SerialOperations()
        // Nothing is queued behind nothing, so asking for none is always met.
        await operations.waitUntilQueued(0)

        let holdFirst = Checkpoint()
        holdFirst.isGated = true
        let first = Task { await operations.run { await holdFirst.pass() } }
        await holdFirst.waitUntilReached()
        let second = Task { await operations.run {} }
        await operations.waitUntilQueued(1)

        await operations.waitUntilQueued(1)
        await operations.waitUntilQueued(0)
        holdFirst.release()
        await first.value
        await second.value
    }
}

struct SignalTests {
    @Test(.timeLimit(.minutes(1)))
    func aWaiterGetsTheValueSentLater() async {
        let signal = Signal<Int>()
        let waiter = Task { await signal.wait() }
        while signal.waiterCount == 0 { await Task.yield() }

        signal.send(7)

        #expect(await waiter.value == 7)
        #expect(signal.waiterCount == 0)
    }

    @Test func aValueSentBeforeIsGivenAtOnce() async {
        let signal = Signal<String>()
        signal.send("early")
        #expect(await signal.wait() == "early")
        #expect(await signal.wait() == "early")
    }

    @Test(.timeLimit(.minutes(1)))
    func everyWaiterGetsTheValue() async {
        let signal = Signal<Int>()
        let waiters = (0..<3).map { _ in Task { await signal.wait() } }
        while signal.waiterCount < 3 { await Task.yield() }

        signal.send(5)

        for waiter in waiters {
            #expect(await waiter.value == 5)
        }
    }

    @Test func onlyTheFirstValueCounts() async {
        let signal = Signal<Int>()
        signal.send(1)
        signal.send(2)
        #expect(await signal.wait() == 1)
    }

    /// Sending nothing is still sending: a recording that began without a problem sends `nil`.
    @Test func anEmptyValueIsStillAValue() async {
        let signal = Signal<RecordingError?>()
        #expect(!signal.isSent)
        signal.send(nil)
        #expect(signal.isSent)
        #expect(await signal.wait() == nil)
    }
}
