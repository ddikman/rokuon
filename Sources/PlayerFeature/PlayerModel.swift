import Foundation
import Observation
import RokuonCore

/// What is playing and the controls over it: one file at a time, loaded into a `PlaybackEngine` and followed by a
/// `Ticker` while it plays. Views read it; `AppFeature` calls it.
///
/// The model knows nothing about the list. When a file reaches its end it rewinds, pauses and calls `onFinished`, and
/// whoever owns the list decides what plays next. A file that cannot be played stops playback and says so in
/// `errorMessage`. It does not call `onFinished`, so nothing else is started on its behalf.
@Observable
public final class PlayerModel {
    public nonisolated enum Status: Equatable, Sendable {
        /// Nothing is loaded.
        case idle
        /// A file plays.
        case playing
        /// A file is loaded and waits where it was left.
        case paused
    }

    /// How often the clock is read while a file plays, in seconds.
    private static let tickInterval: TimeInterval = 0.05

    public private(set) var status = Status.idle
    public private(set) var currentURL: URL?
    /// What the header says about the file. `nil` while nothing plays, when the file's header could not be read, and
    /// for a moment after a file starts, because the header is read off the main actor once `play(_:)` has returned.
    public private(set) var info: AudioFileInfo?
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0
    /// Why the last file could not be played, in words for the person. Cleared by `dismissError()` and by the next file
    /// that plays.
    public private(set) var errorMessage: String?
    /// Called when a file plays to its end. By then the model has rewound to the start and paused, so the handler may
    /// call `play(_:)` for the next file. Never called for a file that could not be played.
    @ObservationIgnored public var onFinished: (() -> Void)?

    /// The read of the playing file's header, from the moment the file starts until it has been dealt with. Internal so
    /// that a test can wait for it.
    @ObservationIgnored private(set) var infoTask: Task<Void, Never>?
    /// Which header is wanted. Every file that starts, every stop and every header set by hand moves it on, and a read
    /// that comes back under a number that is gone is dropped.
    @ObservationIgnored private var infoRun = 0

    private let engine: any PlaybackEngine
    private let ticker: any Ticker
    private let loadInfo: @Sendable (URL) -> AudioFileInfo?

    /// - Parameter loadInfo: Reads the header of a file that has started to play. It runs off the main actor, once per
    ///   file and after `play(_:)` has returned, and `nil` means the header could not be read.
    public init(
        engine: any PlaybackEngine,
        ticker: any Ticker,
        loadInfo: @escaping @Sendable (URL) -> AudioFileInfo? = { try? AudioFileInfo.load(from: $0) },
    ) {
        self.engine = engine
        self.ticker = ticker
        self.loadInfo = loadInfo
        engine.onFinish = { [weak self] in self?.engineDidFinish() }
        engine.onFailure = { [weak self] in self?.engineDidFail() }
    }

    /// The player for the app: `AVAudioPlayer` and a timer on the main run loop.
    public static func live() -> PlayerModel {
        PlayerModel(engine: AVAudioPlayerEngine(), ticker: TimerTicker())
    }

    // MARK: Derived values

    /// How far into the file playback is, from 0 to 1. `0` when nothing is loaded.
    public var progress: Double {
        guard duration > 0 else { return 0 }
        return min(max(currentTime / duration, 0), 1)
    }

    /// The time left in the file, never below zero.
    public var remaining: TimeInterval {
        max(duration - currentTime, 0)
    }

    /// The file's name with its extension, `""` while nothing is loaded.
    public var title: String {
        currentURL?.lastPathComponent ?? ""
    }

    /// Whether a file is loaded, playing or paused.
    public var isActive: Bool {
        status != .idle
    }

    // MARK: Controls

    /// Loads the file and plays it from the start, replacing whatever was playing. Returns whether it plays.
    ///
    /// A file that cannot be played, because it will not open or because it will not start, stops playback altogether,
    /// sets `errorMessage` and returns `false`. The answer comes from the engine alone. The file's header is read
    /// afterwards, off the main actor, and `info` is `nil` until it arrives.
    @discardableResult
    public func play(_ url: URL) -> Bool {
        do {
            try engine.load(url)
        } catch {
            failToPlay(url.lastPathComponent)
            return false
        }
        engine.play()
        guard engine.isPlaying else {
            failToPlay(url.lastPathComponent)
            return false
        }
        currentURL = url
        duration = engine.duration
        currentTime = 0
        errorMessage = nil
        status = .playing
        startTicking()
        startReadingInfo(of: url)
        return true
    }

    /// Pauses what plays and resumes what is paused. Does nothing while nothing is loaded.
    ///
    /// A resume that does not start is the file failing, as a `play(_:)` that does not start is. The exception is a
    /// file that waits at its end: there is nothing left to play, so it finishes.
    public func togglePlayPause() {
        switch status {
        case .idle: break
        case .playing: pause()
        case .paused: resume()
        }
    }

    /// Pauses what plays. Does nothing otherwise.
    public func pause() {
        guard status == .playing else { return }
        engine.pause()
        ticker.stop()
        currentTime = engine.currentTime
        status = .paused
    }

    /// Stops and forgets the file. The list still has it; the player does not.
    public func stop() {
        stopPlayback()
    }

    /// Goes back to the start of the file. A file that plays keeps playing and a paused one stays paused.
    public func restart() {
        guard isActive else { return }
        engine.seek(to: 0)
        currentTime = engine.currentTime
    }

    /// Moves to a point in the file, 0 for the start and 1 for the end. A fraction below 0 goes to the start and one
    /// above 1 to the end. One that is not a finite number, infinities included, goes to the start.
    public func seek(toFraction fraction: Double) {
        guard isActive else { return }
        let clamped = fraction.isFinite ? min(max(fraction, 0), 1) : 0
        engine.seek(to: clamped * duration)
        currentTime = engine.currentTime
    }

    public func dismissError() {
        errorMessage = nil
    }

    /// Shows `message` until it is dismissed or the next file plays. A file that cannot be played ends up here, and so
    /// do the previews, which have no other way to put a message up.
    func showError(_ message: String) {
        errorMessage = message
    }

    /// Sets the header by hand and drops the read that is under way, which would otherwise replace it. The previews use
    /// this, because a picture cannot wait for a read to come back.
    func showInfo(_ info: AudioFileInfo?) {
        forgetInfo()
        self.info = info
    }

    // MARK: Following the engine

    private func resume() {
        engine.play()
        guard engine.isPlaying else {
            // Nothing started. A file that waits at its end has nothing left to play, and that is it finishing. Anywhere
            // else the engine could not start the file, and that is it failing.
            if engine.duration > 0, engine.currentTime >= engine.duration {
                finishFile()
            } else {
                failToPlay(title)
            }
            return
        }
        status = .playing
        startTicking()
    }

    /// A file that cannot be played: playback stops with nothing loaded and the person is told. `onFinished` is for a
    /// file that played to its end, so it is not called, and nothing else starts on this file's behalf.
    private func failToPlay(_ fileName: String) {
        stopPlayback()
        showError(PlaybackError.unplayable(fileName).localizedDescription)
    }

    private func stopPlayback() {
        ticker.stop()
        engine.unload()
        status = .idle
        currentURL = nil
        currentTime = 0
        duration = 0
        forgetInfo()
    }

    private func startTicking() {
        // The ticker keeps its closure until it is stopped, so it must not keep the model.
        ticker.start(every: Self.tickInterval) { [weak self] in self?.tick() }
    }

    private func tick() {
        currentTime = engine.currentTime
    }

    /// The engine says the file has reached its end.
    private func engineDidFinish() {
        // An end that arrives after the pause is one the person has already stepped over.
        guard status == .playing else { return }
        finishFile()
    }

    /// The engine says the file cannot be played any further.
    private func engineDidFail() {
        // The same goes for a failure that arrives after a pause or a stop.
        guard status == .playing else { return }
        failToPlay(title)
    }

    /// The file has played to its end, or waited at it. The model is brought up to date before `onFinished` is called, so
    /// the handler finds it paused at the start and may play another file without anything here undoing that. The call
    /// is the last thing that happens, and every caller leaves it so.
    private func finishFile() {
        ticker.stop()
        engine.seek(to: 0)
        currentTime = 0
        status = .paused
        onFinished?()
    }

    // MARK: Reading the header

    /// Starts the read of the playing file's header. `info` is `nil` until the read is back, so the last file's summary
    /// never shows under this file's name.
    private func startReadingInfo(of url: URL) {
        forgetInfo()
        let run = infoRun
        let loadInfo = loadInfo
        infoTask = Task { [weak self] in
            let info = await Self.readInfo(of: url, with: loadInfo)
            self?.finishReadingInfo(info, run: run)
        }
    }

    /// A read is back, on the main actor. It is kept only if it is still the one that is wanted: a file that was
    /// replaced or stopped while it ran has no use for it.
    private func finishReadingInfo(_ info: AudioFileInfo?, run: Int) {
        guard run == infoRun else { return }
        self.info = info
    }

    /// Drops the header and abandons the read that is under way, if there is one. A read that has begun cannot be
    /// interrupted, so it runs to its end and its result is thrown away. One that has not begun is cancelled, and never
    /// opens its file.
    private func forgetInfo() {
        infoRun += 1
        infoTask?.cancel()
        infoTask = nil
        info = nil
    }

    /// Opening a file and reading its header blocks, and takes long for a big file whose format does not state its
    /// length, so it never happens on the main actor.
    @concurrent
    private static func readInfo(
        of url: URL,
        with loadInfo: @Sendable (URL) -> AudioFileInfo?,
    ) async -> AudioFileInfo? {
        // A file that was passed over before its turn came is not opened at all.
        guard !Task.isCancelled else { return nil }
        return loadInfo(url)
    }
}
