import RokuonCore
import Testing

@MainActor
struct TickerTests {
    @Test func manualTicker() {
        let ticker = ManualTicker()
        var ticks = 0

        // Before start there is nothing to run.
        ticker.fire()
        #expect(!ticker.isRunning)
        #expect(ticker.interval == nil)

        ticker.start(every: 0.05) { ticks += 1 }
        #expect(ticker.isRunning)
        #expect(ticker.interval == 0.05)
        #expect(ticks == 0)

        ticker.fire()
        #expect(ticks == 1)
        ticker.fire()
        ticker.fire()
        #expect(ticks == 3)

        ticker.stop()
        #expect(!ticker.isRunning)
        #expect(ticker.interval == nil)
        ticker.fire()
        #expect(ticks == 3)
    }

    @Test func manualTickerStartsAgainWithTheNewClosureAndInterval() {
        let ticker = ManualTicker()
        var first = 0
        var second = 0

        ticker.start(every: 0.05) { first += 1 }
        ticker.start(every: 0.2) { second += 1 }
        ticker.fire()

        #expect(ticker.isRunning)
        #expect(ticker.interval == 0.2)
        #expect(first == 0)
        #expect(second == 1)
    }

    @Test func manualTickerMayStopItselfFromItsTick() {
        let ticker = ManualTicker()
        var ticks = 0

        ticker.start(every: 0.05) {
            ticks += 1
            ticker.stop()
        }
        ticker.fire()
        ticker.fire()

        #expect(ticks == 1)
        #expect(!ticker.isRunning)
    }

    /// The real clock, driven by the main run loop. It waits for the ticks rather than for a length of time, and the
    /// third tick stops the ticker, so there can be no fourth.
    @Test(.timeLimit(.minutes(1)))
    func timerTickerTicksOnTheMainActorUntilStopped() async {
        let ticker = TimerTicker()
        let counter = TickCounter()

        await withCheckedContinuation { continuation in
            ticker.start(every: 0.005) {
                counter.ticks += 1
                if counter.ticks == 3 {
                    ticker.stop()
                    continuation.resume()
                }
            }
        }

        #expect(counter.ticks == 3)
    }
}

@MainActor
private final class TickCounter {
    var ticks = 0
}
