import Foundation
import Observation
import RokuonCore

/// What is playing and the controls over it: one file at a time, loaded into a `PlaybackEngine` and followed by a
/// `Ticker` while it plays. Views read it; `AppFeature` calls it.
///
/// The model knows nothing about the list. When a file reaches its end it rewinds, pauses and calls `onFinished`, and
/// whoever owns the list decides what plays next.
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
    /// What the header says about the file, `nil` while nothing plays or when the file's header could not be read.
    public private(set) var info: AudioFileInfo?
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0
    /// Why the last file could not be played, in words for the person. Cleared by `dismissError()` and by the next file
    /// that plays.
    public private(set) var errorMessage: String?
    /// Called when a file reaches its end. By then the model has rewound to the start and paused, so the handler may
    /// call `play(_:)` for the next file.
    @ObservationIgnored public var onFinished: (() -> Void)?

    private let engine: any PlaybackEngine
    private let ticker: any Ticker
    private let loadInfo: (URL) -> AudioFileInfo?

    /// - Parameter loadInfo: Reads the header of a file that is about to play. It runs on the main actor, once per
    ///   file, and `nil` means the header could not be read.
    public init(
        engine: any PlaybackEngine,
        ticker: any Ticker,
        loadInfo: @escaping (URL) -> AudioFileInfo? = { try? AudioFileInfo.load(from: $0) },
    ) {
        self.engine = engine
        self.ticker = ticker
        self.loadInfo = loadInfo
        engine.onFinish = { [weak self] in self?.engineDidFinish() }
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
    /// A file that cannot be played stops playback altogether, sets `errorMessage` and returns `false`. Opening one
    /// local file takes a moment, so this runs on the main actor and the caller has its answer at once.
    @discardableResult
    public func play(_ url: URL) -> Bool {
        do {
            try engine.load(url)
        } catch {
            stopPlayback()
            showError(PlaybackError.unplayable(url.lastPathComponent).localizedDescription)
            return false
        }
        currentURL = url
        info = loadInfo(url)
        duration = engine.duration
        currentTime = 0
        errorMessage = nil
        engine.play()
        status = .playing
        startTicking()
        return true
    }

    /// Pauses what plays and resumes what is paused. Does nothing while nothing is loaded.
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

    // MARK: Following the engine

    private func resume() {
        engine.play()
        status = .playing
        startTicking()
    }

    private func stopPlayback() {
        ticker.stop()
        engine.unload()
        status = .idle
        currentURL = nil
        info = nil
        currentTime = 0
        duration = 0
    }

    private func startTicking() {
        // The ticker keeps its closure until it is stopped, so it must not keep the model.
        ticker.start(every: Self.tickInterval) { [weak self] in self?.tick() }
    }

    private func tick() {
        currentTime = engine.currentTime
    }

    /// The engine says the file has reached its end. The model is brought up to date before `onFinished` is called, so
    /// the handler finds it paused at the start and may play another file without anything here undoing that.
    private func engineDidFinish() {
        // An end that arrives after the pause is one the person has already stepped over.
        guard status == .playing else { return }
        ticker.stop()
        engine.seek(to: 0)
        currentTime = 0
        status = .paused
        onFinished?()
    }
}
