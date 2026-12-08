import Foundation

/// The seam between the player and the hardware: one audio file at a time, loaded, played, paused and moved around in.
///
/// An engine is used from the main actor only, and never calls back from inside one of its own methods: when playback
/// comes to an end it says so later, through `onFinish` or `onFailure`, one of them and once for each run.
///
/// A `play()` that does not start reports nothing. The caller finds out from `isPlaying`, which stays `false`.
public protocol PlaybackEngine: AnyObject {
    /// How far into the file playback is, in seconds. `0` while nothing is loaded.
    var currentTime: TimeInterval { get }
    /// The length of the loaded file in seconds. `0` while nothing is loaded.
    var duration: TimeInterval { get }
    var isPlaying: Bool { get }
    /// Called on the main actor when playback reaches the end of the file. Never from inside one of the engine's own
    /// methods, and never for a file that has been unloaded.
    var onFinish: (() -> Void)? { get set }
    /// Called on the main actor when playback stops by itself before the end, because the file cannot be decoded any
    /// further. Never from inside one of the engine's own methods, and never for a file that has been unloaded.
    var onFailure: (() -> Void)? { get set }

    /// Loads a file and drops the one that was loaded, without playing. Throws when the file cannot be played, and
    /// nothing is loaded then.
    func load(_ url: URL) throws
    /// Plays the loaded file from where it is. Does nothing while nothing is loaded.
    func play()
    func pause()
    /// Moves to `time` seconds into the file. A time before the start goes to the start, a time after the end goes to
    /// the end, and a time that is not a finite number goes to the start. The file keeps playing or stays paused.
    func seek(to time: TimeInterval)
    /// Stops playback and drops the loaded file.
    func unload()
}

extension PlaybackEngine {
    /// Where a `seek(to:)` lands: `time` kept inside the loaded file, and the start for a time that is not finite.
    func clamped(_ time: TimeInterval) -> TimeInterval {
        guard time.isFinite else { return 0 }
        return min(max(time, 0), max(duration, 0))
    }
}

/// A file could not be played. The message is what the person sees.
nonisolated enum PlaybackError: LocalizedError, Equatable, Sendable {
    /// The file's name, without its folder.
    case unplayable(String)

    var errorDescription: String? {
        switch self {
        case .unplayable(let name): "Couldn't play \(name)."
        }
    }
}
