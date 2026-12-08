import Foundation

/// How a level in decibels becomes a position on the meter.
public nonisolated enum LevelScale {
    /// The level at and below which the meter shows nothing.
    private static let silenceDecibels: Float = -60

    /// `decibels` as a number from 0 (silence, -60 dB or less) to 1 (full scale, 0 dB or more), spread evenly in
    /// between. A level that is not a number counts as silence.
    public static func normalized(decibels: Float) -> Float {
        guard !decibels.isNaN else { return 0 }
        return min(max((decibels - silenceDecibels) / -silenceDecibels, 0), 1)
    }
}
