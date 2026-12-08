import Foundation

/// A repeating clock on the main actor. Models take one through their initialiser instead of making a `Timer`, so a
/// test or a preview can drive time by hand with a `ManualTicker`.
@MainActor
public protocol Ticker: AnyObject {
    /// Runs `tick` every `interval` seconds until `stop()`. Starting a ticker that is running replaces its closure and
    /// interval.
    ///
    /// The ticker keeps `tick` until `stop()` or the next `start`, so a model that starts one captures itself weakly
    /// in it: otherwise the two hold each other for as long as the ticker runs.
    func start(every interval: TimeInterval, _ tick: @escaping @MainActor () -> Void)
    func stop()
}

/// The real clock: a repeating `Timer` on the main run loop, in the `.common` modes so the UI keeps updating while a
/// menu is open or a drag is under way.
@MainActor
public final class TimerTicker: Ticker {
    private var timer: Timer?

    public init() {}

    /// A ticker dropped while it runs must not leave its timer on the run loop.
    isolated deinit {
        timer?.invalidate()
    }

    public func start(every interval: TimeInterval, _ tick: @escaping @MainActor () -> Void) {
        stop()
        let timer = Timer(timeInterval: interval, repeats: true) { _ in
            // The main run loop calls this on the main thread, which is where the main actor runs.
            MainActor.assumeIsolated { tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }
}

/// A clock that only ticks when told to, for tests and previews: `fire()` runs the tick once, right now.
@MainActor
public final class ManualTicker: Ticker {
    /// Whether `start` has been called since the last `stop`.
    public private(set) var isRunning = false
    /// The interval the ticker was started with, `nil` while it is stopped.
    public private(set) var interval: TimeInterval?
    private var tick: (@MainActor () -> Void)?

    public init() {}

    public func start(every interval: TimeInterval, _ tick: @escaping @MainActor () -> Void) {
        self.interval = interval
        self.tick = tick
        isRunning = true
    }

    public func stop() {
        isRunning = false
        interval = nil
        tick = nil
    }

    /// Runs the tick once if the ticker is running, and does nothing otherwise.
    public func fire() {
        guard isRunning else { return }
        tick?()
    }
}
