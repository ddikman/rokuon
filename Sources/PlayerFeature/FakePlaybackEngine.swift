import Foundation

/// A `PlaybackEngine` that plays nothing, for tests, previews and `AppFeature`. Every file it loads is as long as the
/// duration it was made with, and time moves only when told to: `advance(by:)` is its clock, and `simulateFailure()`
/// is a file that stops being playable.
public final class FakePlaybackEngine: PlaybackEngine {
    public var onFinish: (() -> Void)?
    public var onFailure: (() -> Void)?
    /// The files `load` refuses. It throws for each of them, as the real engine does for a file it cannot decode.
    public var failingURLs: Set<URL> = []
    /// The loaded file, `nil` after `unload()` and after a `load` that failed.
    public private(set) var loadedURL: URL?
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var isPlaying = false

    /// The length of the loaded file, `0` while none is loaded.
    public var duration: TimeInterval {
        loadedURL == nil ? 0 : fileDuration
    }

    private let fileDuration: TimeInterval

    public init(duration: TimeInterval = 10) {
        fileDuration = duration
    }

    public func load(_ url: URL) throws {
        unload()
        guard !failingURLs.contains(url) else {
            throw PlaybackError.unplayable(url.lastPathComponent)
        }
        loadedURL = url
    }

    public func play() {
        guard loadedURL != nil else { return }
        isPlaying = true
    }

    public func pause() {
        isPlaying = false
    }

    public func seek(to time: TimeInterval) {
        guard loadedURL != nil else { return }
        currentTime = clamped(time)
    }

    public func unload() {
        loadedURL = nil
        currentTime = 0
        isPlaying = false
    }

    /// Lets `seconds` of the file go by. Does nothing unless the engine is playing. On reaching the end it stops with
    /// `currentTime` at `duration` and calls `onFinish`, after its own state is up to date, so a handler may load and
    /// play another file.
    public func advance(by seconds: TimeInterval) {
        guard isPlaying else { return }
        currentTime = clamped(currentTime + seconds)
        guard currentTime >= duration else { return }
        isPlaying = false
        onFinish?()
    }

    /// Stops playback and calls `onFailure`, as a file that cannot be decoded any further does. The engine's own state is
    /// up to date by then, so a handler may load another file. Does nothing unless the engine is playing.
    public func simulateFailure() {
        guard isPlaying else { return }
        isPlaying = false
        onFailure?()
    }
}
