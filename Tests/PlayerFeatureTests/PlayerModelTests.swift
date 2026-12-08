import Foundation
import PlayerFeature
import RokuonCore
import Testing

/// `PlayerModel` through its public API, with a `FakePlaybackEngine` and a `ManualTicker` at the seams. The fake plays a
/// ten second file whatever its name, and a test moves time by hand: `engine.advance(by:)` plays, `ticker.fire()` lets
/// the model look at the clock.
///
/// The header read, which happens off the main actor after `play(_:)` has returned, is in `PlayerModelInfoTests`.
struct PlayerModelTests {
    private let engine = FakePlaybackEngine(duration: 10)
    private let ticker = ManualTicker()
    private let model: PlayerModel
    private let a = URL(fileURLWithPath: "/music/a.wav")
    private let b = URL(fileURLWithPath: "/music/b.wav")

    init() {
        model = PlayerModel(engine: engine, ticker: ticker, loadInfo: { _ in nil })
    }

    // MARK: Playing

    @Test func playLoadsAndStarts() {
        let started = model.play(a)

        #expect(started)
        #expect(model.status == .playing)
        #expect(model.currentURL == a)
        #expect(model.duration == 10)
        #expect(model.title == "a.wav")
        #expect(model.isActive)
        #expect(engine.loadedURL == a)
        #expect(engine.isPlaying)
        #expect(ticker.isRunning)
        #expect(ticker.interval == 0.05)
    }

    @Test func playingTheSameFileAgainStartsItOver() {
        model.play(a)
        engine.advance(by: 6)
        ticker.fire()

        model.play(a)

        #expect(model.status == .playing)
        #expect(model.currentTime == 0)
        #expect(engine.currentTime == 0)
        #expect(engine.isPlaying)
    }

    @Test func tickUpdatesTime() {
        model.play(a)

        engine.advance(by: 2)
        ticker.fire()

        #expect(model.currentTime == 2)
        #expect(model.progress == 0.2)
        #expect(model.remaining == 8)
    }

    // MARK: Pausing

    @Test func togglePausesAndResumes() {
        model.play(a)

        model.togglePlayPause()
        #expect(model.status == .paused)
        #expect(!ticker.isRunning)
        #expect(!engine.isPlaying)

        model.togglePlayPause()
        #expect(model.status == .playing)
        #expect(ticker.isRunning)
        #expect(engine.isPlaying)
    }

    @Test func pausingKeepsTheTimeReachedWithoutWaitingForATick() {
        model.play(a)
        engine.advance(by: 3)

        model.pause()

        #expect(model.currentTime == 3)
        #expect(model.status == .paused)
    }

    @Test func toggleWhenIdleDoesNothing() {
        model.togglePlayPause()

        #expect(model.status == .idle)
        #expect(!ticker.isRunning)
        #expect(!engine.isPlaying)
        #expect(engine.loadedURL == nil)
    }

    @Test func pauseWhenIdleDoesNothing() {
        model.pause()

        #expect(model.status == .idle)
        #expect(!ticker.isRunning)
    }

    // MARK: Reaching the end

    @Test func finishingRewindsAndNotifies() {
        var finished = 0
        model.onFinished = { finished += 1 }
        model.play(a)

        engine.advance(by: 10)

        #expect(model.status == .paused)
        #expect(model.currentTime == 0)
        #expect(engine.currentTime == 0)
        #expect(!engine.isPlaying)
        #expect(!ticker.isRunning)
        #expect(engine.loadedURL == a)
        #expect(model.currentURL == a)
        #expect(finished == 1)

        // Nothing is playing any more, so nothing can finish again.
        engine.advance(by: 10)
        ticker.fire()
        #expect(finished == 1)
    }

    @Test func finishHandlerMayStartAnotherFile() {
        model.onFinished = { [weak model, b] in model?.play(b) }
        model.play(a)

        engine.advance(by: 10)

        #expect(model.status == .playing)
        #expect(model.currentURL == b)
        #expect(model.currentTime == 0)
        #expect(engine.loadedURL == b)
        #expect(engine.isPlaying)
        #expect(ticker.isRunning)
    }

    @Test func finishHandlerMayStopThePlayer() {
        var finished = 0
        model.onFinished = { [weak model] in
            finished += 1
            model?.stop()
        }
        model.play(a)

        engine.advance(by: 10)

        #expect(model.status == .idle)
        #expect(model.currentURL == nil)
        #expect(model.currentTime == 0)
        #expect(engine.loadedURL == nil)
        #expect(!engine.isPlaying)
        #expect(!ticker.isRunning)
        #expect(finished == 1)
    }

    @Test func finishHandlerMayStartAFileThatFails() {
        engine.failingURLs = [b]
        var finished = 0
        model.onFinished = { [weak model, b] in
            finished += 1
            model?.play(b)
        }
        model.play(a)

        engine.advance(by: 10)

        #expect(model.status == .idle)
        #expect(model.currentURL == nil)
        #expect(model.errorMessage == "Couldn't play b.wav.")
        #expect(engine.loadedURL == nil)
        #expect(!ticker.isRunning)
        // The failed file did not finish, so the handler is not asked again.
        #expect(finished == 1)
    }

    @Test func aFinishedFileCanBePlayedAgainAndFinishesAgain() {
        var finished = 0
        model.onFinished = { finished += 1 }
        model.play(a)
        engine.advance(by: 10)

        model.togglePlayPause()
        #expect(model.status == .playing)
        #expect(model.currentTime == 0)

        engine.advance(by: 10)
        #expect(model.status == .paused)
        #expect(finished == 2)
    }

    /// The user's pause wins over an end the engine reported a moment too late.
    @Test func aFinishReportedWhilePausedIsIgnored() {
        var finished = 0
        model.onFinished = { finished += 1 }
        model.play(a)
        engine.advance(by: 4)
        model.pause()

        engine.onFinish?()

        #expect(model.status == .paused)
        #expect(model.currentTime == 4)
        #expect(finished == 0)
    }

    // MARK: Failing

    @Test func playFailureSetsMessage() {
        engine.failingURLs = [a]

        let started = model.play(a)

        #expect(!started)
        #expect(model.status == .idle)
        #expect(model.currentURL == nil)
        #expect(model.info == nil)
        #expect(model.errorMessage == "Couldn't play a.wav.")
        #expect(!ticker.isRunning)
    }

    @Test func failureWhilePlayingStopsCurrentFile() {
        model.play(a)
        engine.failingURLs = [b]

        let started = model.play(b)

        #expect(!started)
        #expect(model.status == .idle)
        #expect(model.currentURL == nil)
        #expect(model.currentTime == 0)
        #expect(model.duration == 0)
        #expect(model.errorMessage == "Couldn't play b.wav.")
        #expect(engine.loadedURL == nil)
        #expect(!engine.isPlaying)
        #expect(!ticker.isRunning)
    }

    /// Spec 3.2: a file that cannot be played stops playback with its message, and nothing else is skipped on its
    /// behalf. `onFinished` is for a file that played to its end, so the list is not asked for the next row.
    @Test func fileFailingMidPlayStopsWithMessage() {
        var finished = 0
        model.onFinished = { finished += 1 }
        model.play(a)
        engine.advance(by: 3)
        ticker.fire()

        engine.simulateFailure()

        #expect(model.status == .idle)
        #expect(model.currentURL == nil)
        #expect(model.currentTime == 0)
        #expect(model.duration == 0)
        #expect(model.info == nil)
        #expect(engine.loadedURL == nil)
        #expect(!engine.isPlaying)
        #expect(!ticker.isRunning)
        #expect(model.errorMessage == "Couldn't play a.wav.")
        #expect(finished == 0)
    }

    @Test func aFailureReportedWhilePausedIsIgnored() {
        var finished = 0
        model.onFinished = { finished += 1 }
        model.play(a)
        engine.advance(by: 4)
        model.pause()

        engine.onFailure?()

        #expect(model.status == .paused)
        #expect(model.currentTime == 4)
        #expect(model.errorMessage == nil)
        #expect(engine.loadedURL == a)
        #expect(finished == 0)
    }

    @Test func aFailureReportedAfterAStopIsIgnored() {
        model.play(a)
        model.stop()

        engine.onFailure?()

        #expect(model.status == .idle)
        #expect(model.errorMessage == nil)
    }

    @Test func startThatDoesNotHappenFails() {
        let stubborn = EngineThatWillNotStart(refusesToStart: true)
        let model = PlayerModel(engine: stubborn, ticker: ticker, loadInfo: { _ in nil })
        var finished = 0
        model.onFinished = { finished += 1 }

        let started = model.play(a)

        #expect(!started)
        #expect(model.status == .idle)
        #expect(model.currentURL == nil)
        #expect(model.info == nil)
        #expect(model.errorMessage == "Couldn't play a.wav.")
        #expect(stubborn.loadedURL == nil)
        #expect(!ticker.isRunning)
        #expect(finished == 0)
    }

    @Test func resumeThatDoesNotHappenFails() {
        let stubborn = EngineThatWillNotStart(refusesToStart: false)
        let model = PlayerModel(engine: stubborn, ticker: ticker, loadInfo: { _ in nil })
        var finished = 0
        model.onFinished = { finished += 1 }
        model.play(a)
        model.seek(toFraction: 0.5)
        model.pause()
        stubborn.refusesToStart = true

        model.togglePlayPause()

        #expect(model.status == .idle)
        #expect(model.currentURL == nil)
        #expect(model.currentTime == 0)
        #expect(model.errorMessage == "Couldn't play a.wav.")
        #expect(stubborn.loadedURL == nil)
        #expect(!ticker.isRunning)
        #expect(finished == 0)
    }

    /// A player that sits at the end of its file has nothing left to start. Pressing play there is the file finishing,
    /// not failing.
    @Test func resumeAtTheEndFinishes() {
        let stubborn = EngineThatWillNotStart(refusesToStart: false)
        let model = PlayerModel(engine: stubborn, ticker: ticker, loadInfo: { _ in nil })
        var finished = 0
        model.onFinished = { finished += 1 }
        model.play(a)
        model.seek(toFraction: 1)
        model.pause()
        stubborn.refusesToStart = true

        model.togglePlayPause()

        #expect(model.status == .paused)
        #expect(model.currentTime == 0)
        #expect(stubborn.currentTime == 0)
        #expect(model.currentURL == a)
        #expect(stubborn.loadedURL == a)
        #expect(model.errorMessage == nil)
        #expect(!ticker.isRunning)
        #expect(finished == 1)
    }

    /// A file with no length is "at its end" from the start, but it has nothing to finish either. When it will not
    /// start, that is a failure like any other.
    @Test func resumeOfAnEmptyFileThatDoesNotHappenFails() {
        let stubborn = EngineThatWillNotStart(refusesToStart: false, fileDuration: 0)
        let model = PlayerModel(engine: stubborn, ticker: ticker, loadInfo: { _ in nil })
        var finished = 0
        model.onFinished = { finished += 1 }
        model.play(a)
        model.pause()
        stubborn.refusesToStart = true

        model.togglePlayPause()

        #expect(model.status == .idle)
        #expect(model.errorMessage == "Couldn't play a.wav.")
        #expect(finished == 0)
    }

    /// `onFinished` is the last thing a resume at the end does, so the handler may play the next file and keep it.
    @Test func resumeAtTheEndMayHandOverToTheNextFile() {
        let stubborn = EngineThatWillNotStart(refusesToStart: false)
        let model = PlayerModel(engine: stubborn, ticker: ticker, loadInfo: { _ in nil })
        model.onFinished = { [weak model, stubborn, b] in
            stubborn.refusesToStart = false
            model?.play(b)
        }
        model.play(a)
        model.seek(toFraction: 1)
        model.pause()
        stubborn.refusesToStart = true

        model.togglePlayPause()

        #expect(model.status == .playing)
        #expect(model.currentURL == b)
        #expect(model.currentTime == 0)
        #expect(stubborn.loadedURL == b)
        #expect(stubborn.isPlaying)
        #expect(ticker.isRunning)
    }

    @Test func nextSuccessfulPlayClearsError() {
        engine.failingURLs = [a]
        model.play(a)
        #expect(model.errorMessage != nil)

        model.play(b)

        #expect(model.errorMessage == nil)
        #expect(model.status == .playing)
    }

    @Test func dismissErrorClearsIt() {
        engine.failingURLs = [a]
        model.play(a)
        #expect(model.errorMessage != nil)

        model.dismissError()

        #expect(model.errorMessage == nil)
    }

    // MARK: Seeking and restarting

    @Test func seekToFraction() {
        model.play(a)

        model.seek(toFraction: 0.5)
        #expect(engine.currentTime == 5)
        #expect(model.currentTime == 5)

        model.seek(toFraction: -1)
        #expect(engine.currentTime == 0)
        #expect(model.currentTime == 0)

        model.seek(toFraction: 2)
        #expect(engine.currentTime == 10)
        #expect(model.currentTime == 10)
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity])
    func seekingToAFractionThatIsNotANumberGoesToTheStart(fraction: Double) {
        model.play(a)
        engine.advance(by: 4)
        ticker.fire()

        model.seek(toFraction: fraction)

        #expect(engine.currentTime == 0)
        #expect(model.currentTime == 0)
    }

    @Test func seekingKeepsAPausedTrackPaused() {
        model.play(a)
        model.pause()

        model.seek(toFraction: 0.3)

        #expect(model.status == .paused)
        #expect(model.currentTime == 3)
        #expect(!engine.isPlaying)
    }

    @Test func seekingWhenIdleDoesNothing() {
        model.seek(toFraction: 0.5)

        #expect(model.status == .idle)
        #expect(model.currentTime == 0)
        #expect(engine.currentTime == 0)
    }

    @Test func restartGoesToZeroAndKeepsPlaying() {
        model.play(a)
        engine.advance(by: 4)
        ticker.fire()
        #expect(model.currentTime == 4)

        model.restart()

        #expect(model.currentTime == 0)
        #expect(engine.currentTime == 0)
        #expect(model.status == .playing)
        #expect(engine.isPlaying)
        #expect(ticker.isRunning)
    }

    @Test func restartKeepsAPausedTrackPaused() {
        model.play(a)
        engine.advance(by: 4)
        model.pause()

        model.restart()

        #expect(model.currentTime == 0)
        #expect(model.status == .paused)
        #expect(!engine.isPlaying)
    }

    @Test func restartWhenIdleDoesNothing() {
        model.restart()

        #expect(model.status == .idle)
        #expect(!engine.isPlaying)
        #expect(engine.loadedURL == nil)
    }

    // MARK: Stopping

    @Test func stopUnloads() {
        model.play(a)
        engine.advance(by: 3)
        ticker.fire()

        model.stop()

        #expect(model.status == .idle)
        #expect(model.currentURL == nil)
        #expect(model.currentTime == 0)
        #expect(model.duration == 0)
        #expect(model.title == "")
        #expect(!model.isActive)
        #expect(model.info == nil)
        #expect(!ticker.isRunning)
        #expect(engine.loadedURL == nil)
        #expect(!engine.isPlaying)
    }

    // MARK: Derived values

    @Test func progressIsZeroWhenDurationIsZero() {
        #expect(model.progress == 0)
        #expect(model.remaining == 0)

        let empty = FakePlaybackEngine(duration: 0)
        let silent = PlayerModel(engine: empty, ticker: ManualTicker(), loadInfo: { _ in nil })
        silent.play(a)

        #expect(silent.duration == 0)
        #expect(silent.progress == 0)
        #expect(silent.remaining == 0)
    }

    @Test func titleIsTheFileNameWithItsExtension() {
        #expect(model.title == "")

        model.play(URL(fileURLWithPath: "/music/Some Folder/stole-money.mp3"))

        #expect(model.title == "stole-money.mp3")
    }

    // MARK: Lifetime

    /// The ticker keeps its closure until it is stopped, and the engine keeps the finish closure for as long as it
    /// lives. Neither may keep the model alive.
    @Test func neitherTheTickerNorTheEngineKeepsTheModelAlive() {
        weak var weakModel: PlayerModel?
        do {
            let model = PlayerModel(engine: engine, ticker: ticker, loadInfo: { _ in nil })
            model.play(a)
            weakModel = model
        }

        #expect(weakModel == nil)
    }
}

/// An engine whose audio hardware will not start: it opens every file, and while `refusesToStart` is set `play()` does
/// nothing, so `isPlaying` stays false. It is a double of its own, not a switch on `FakePlaybackEngine`, because only
/// these tests have a use for an engine that lets the model down.
private final class EngineThatWillNotStart: PlaybackEngine {
    var onFinish: (() -> Void)?
    var onFailure: (() -> Void)?
    var refusesToStart: Bool
    private(set) var loadedURL: URL?
    private(set) var currentTime: TimeInterval = 0
    private(set) var isPlaying = false

    /// The length of the loaded file, `0` while none is loaded.
    var duration: TimeInterval {
        loadedURL == nil ? 0 : fileDuration
    }

    private let fileDuration: TimeInterval

    init(refusesToStart: Bool, fileDuration: TimeInterval = 10) {
        self.refusesToStart = refusesToStart
        self.fileDuration = fileDuration
    }

    func load(_ url: URL) throws {
        unload()
        loadedURL = url
    }

    func play() {
        guard loadedURL != nil, !refusesToStart else { return }
        isPlaying = true
    }

    func pause() {
        isPlaying = false
    }

    func seek(to time: TimeInterval) {
        guard loadedURL != nil else { return }
        currentTime = min(max(time, 0), duration)
    }

    func unload() {
        loadedURL = nil
        currentTime = 0
        isPlaying = false
    }
}
