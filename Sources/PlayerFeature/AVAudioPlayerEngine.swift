import AVFoundation
import Foundation
import RokuonCore
import os

private let logger = Logger.rokuon("Player")

/// The live engine: one `AVAudioPlayer` for the loaded file.
///
/// Loading only reads the file. The audio device is first touched when playback starts.
public final class AVAudioPlayerEngine: PlaybackEngine {
    public var onFinish: (() -> Void)?
    public var onFailure: (() -> Void)?

    /// The loaded file's player and the delegate that listens to it. Internal rather than private so the tests can make
    /// the delegate's calls by hand, because nothing in a test may start playback.
    private(set) var player: AVAudioPlayer?
    private(set) var endDelegate: PlaybackEndDelegate?

    /// Which load the delegate's callbacks belong to. `load` and `unload` each start a new one, so a callback that was
    /// already on its way from a file that has gone is recognised and dropped.
    private var generation = 0
    /// Whether `onFinish` or `onFailure` has been called since the file was loaded or last played. The first end of a
    /// run counts, and a second callback for the same run, such as a failed finish after a decode error, does not.
    private var hasReportedEnd = false

    public init() {}

    public var currentTime: TimeInterval {
        player?.currentTime ?? 0
    }

    public var duration: TimeInterval {
        player?.duration ?? 0
    }

    public var isPlaying: Bool {
        player?.isPlaying ?? false
    }

    public func load(_ url: URL) throws {
        unload()
        let player: AVAudioPlayer
        do {
            player = try AVAudioPlayer(contentsOf: url)
        } catch {
            logger.error("Couldn't load \(url.lastPathComponent): \(String(describing: error), privacy: .public)")
            throw PlaybackError.unplayable(url.lastPathComponent)
        }

        let delegate = PlaybackEndDelegate(generation: generation) { [weak self] generation, end in
            self?.playerEnded(generation: generation, end: end)
        }
        // The player keeps its delegate unretained, so the engine holds it for as long as the player lives.
        player.delegate = delegate
        self.player = player
        endDelegate = delegate
        hasReportedEnd = false
    }

    public func play() {
        guard let player else { return }
        hasReportedEnd = false
        if !player.play() {
            // `AVAudioPlayer` starts the audio hardware as it plays and says no when that fails. No callback will come,
            // and the engine does not make one up: the caller sees `isPlaying` stay false.
            logger.error("The player would not start \(player.url?.lastPathComponent ?? "the file")")
        }
    }

    public func pause() {
        player?.pause()
    }

    public func seek(to time: TimeInterval) {
        guard let player else { return }
        player.currentTime = clamped(time)
    }

    public func unload() {
        generation += 1
        player?.delegate = nil
        player?.stop()
        player = nil
        endDelegate = nil
    }

    /// The delegate's report, now on the main actor. It ends the run if it belongs to the file that is loaded and the
    /// run has not ended already. A file that played to its end goes to `onFinish`, and one that stopped short of it
    /// goes to `onFailure`, never to both. The engine's state is settled before either is called, because the handler
    /// may load another file from inside it.
    private func playerEnded(generation: Int, end: PlaybackEnd) {
        guard generation == self.generation, !hasReportedEnd else { return }
        hasReportedEnd = true
        switch end {
        case .reachedTheEnd:
            onFinish?()
        case .failed(let reason):
            logger.error("Playback stopped before the end of the file: \(reason, privacy: .public)")
            player?.stop()
            onFailure?()
        }
    }
}

/// What `AVAudioPlayer` says about the end of a file, in values that may cross to the main actor.
nonisolated enum PlaybackEnd: Sendable, Equatable {
    /// The file played to its end.
    case reachedTheEnd
    /// Playback stopped early. The reason is for the log.
    case failed(String)
}

/// The delegate of one `AVAudioPlayer`. It hands the player's end-of-file callbacks to the engine on the main actor.
///
/// `AVAudioPlayerDelegate` is main-actor isolated in the SDK, but AVFoundation calls it from a queue of its own with no
/// promise about which, so both methods are `nonisolated`. Each takes what it needs out of the callback, the number of
/// the load it belongs to and a `Sendable` outcome, and leaves for the main actor in a task. The player does not cross
/// over, and nothing here touches the engine's state.
final class PlaybackEndDelegate: NSObject, AVAudioPlayerDelegate {
    private nonisolated let generation: Int
    private nonisolated let deliver: @MainActor @Sendable (_ generation: Int, _ end: PlaybackEnd) -> Void

    init(generation: Int, deliver: @escaping @MainActor @Sendable (_ generation: Int, _ end: PlaybackEnd) -> Void) {
        self.generation = generation
        self.deliver = deliver
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        send(flag ? .reachedTheEnd : .failed("the player did not finish the file cleanly"))
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        send(.failed(error.map { String(describing: $0) } ?? "the file could not be decoded"))
    }

    private nonisolated func send(_ end: PlaybackEnd) {
        let generation = generation
        let deliver = deliver
        Task { @MainActor in deliver(generation, end) }
    }
}
