import Foundation
import RokuonCore

extension PlayerModel {
    /// A model in one visual state, for the preview renderer and SwiftUI previews. It is built on a `FakePlaybackEngine`
    /// and a `ManualTicker`, so nothing here opens a file, plays a sound or starts a timer. Its header and its notice
    /// are set by hand.
    ///
    /// - Parameters:
    ///   - fileName: The file that plays. Its extension names the format in the meta line.
    ///   - status: `.playing` and `.paused` load the file and put it `currentTime` seconds in. `.idle` loads nothing,
    ///     and `currentTime` and `duration` mean nothing then.
    ///   - errorMessage: A notice to show on top of that state.
    public static func preview(
        fileName: String = "stole-money.mp3",
        status: Status = .playing,
        currentTime: TimeInterval = 5,
        duration: TimeInterval = 13,
        errorMessage: String? = nil,
    ) -> PlayerModel {
        let engine = FakePlaybackEngine(duration: duration)
        let ticker = ManualTicker()
        // The header is read after `play(_:)` has returned, and a render cannot wait for that. The model is given its
        // header by hand below, so the loader has nothing to read.
        let model = PlayerModel(engine: engine, ticker: ticker, loadInfo: { _ in nil })

        if status != .idle {
            let url = URL(fileURLWithPath: "/Previews").appendingPathComponent(fileName)
            model.play(url)
            engine.seek(to: currentTime)
            ticker.fire()
            if status == .paused {
                model.pause()
            }
            let header = AudioFileInfo(
                duration: duration,
                sampleRate: 44_100,
                channelCount: 2,
                formatName: url.pathExtension.uppercased(),
                bitDepth: nil,
            )
            model.showInfo(header)
        }
        if let errorMessage {
            model.showError(errorMessage)
        }
        return model
    }
}
