import Foundation
import PlayerFeature
import RokuonCore
import Testing

/// `PlayerModel` through its public API, with a `FakePlaybackEngine` and a `ManualTicker` at the seams. The fake plays a
/// ten second file whatever its name, and a test moves time by hand: `engine.advance(by:)` plays, `ticker.fire()` lets
/// the model look at the clock.
struct PlayerModelTests {
    private static let info = AudioFileInfo(
        duration: 10,
        sampleRate: 44_100,
        channelCount: 2,
        formatName: "MP3",
        bitDepth: nil,
    )

    private let engine = FakePlaybackEngine(duration: 10)
    private let ticker = ManualTicker()
    private let model: PlayerModel
    private let a = URL(fileURLWithPath: "/music/a.wav")
    private let b = URL(fileURLWithPath: "/music/b.wav")

    init() {
        model = PlayerModel(engine: engine, ticker: ticker, loadInfo: { _ in Self.info })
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

    @Test func playPublishesTheHeaderInfo() {
        model.play(a)

        #expect(model.info == Self.info)
    }

    @Test func aFileWhoseHeaderCannotBeReadStillPlays() {
        let model = PlayerModel(engine: engine, ticker: ticker, loadInfo: { _ in nil })

        let started = model.play(a)

        #expect(started)
        #expect(model.status == .playing)
        #expect(model.info == nil)
        #expect(model.duration == 10)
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
        #expect(model.info != nil)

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
