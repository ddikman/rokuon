import Foundation

/// How the record dot beats while recording, as a function of the recording clock.
///
/// The beat follows the elapsed time the model already ticks, instead of running an animation of its own. A picture of
/// the recorder is then a fixed moment of the beat, the same every time, and a view that is not on screen does no
/// work. The dot holds still at full strength when Reduce Motion is on, which the view decides.
nonisolated enum RecordingPulse {
    /// One beat in seconds. The scenes show the clock at 12.4 s, which is ten beats, so a picture shows the dot at full
    /// strength.
    static let period: TimeInterval = 1.24
    /// How dim the dot gets between beats. It never goes out: a dark dot would look like a recording that stopped.
    static let dimmest = 0.35

    /// The dot's opacity at `elapsed` seconds: 1 on the beat, `dimmest` half way between beats, smoothly in between.
    static func opacity(at elapsed: TimeInterval) -> Double {
        guard elapsed.isFinite else { return 1 }
        let wave = (1 + cos(2 * .pi * elapsed / period)) / 2
        return dimmest + (1 - dimmest) * wave
    }
}
