import CoreGraphics

/// The pure part of the scrub bar: turning a pointer position into a position in the track.
public nonisolated enum ScrubMath {
    /// Where an x position falls in a track `width` points wide, from 0 (the start) to 1 (the end).
    /// A position outside the track is clamped to the nearest end, and a track without width is at 0.
    public static func fraction(forX x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        let fraction = Double(x / width)
        guard !fraction.isNaN else { return 0 }
        return min(max(fraction, 0), 1)
    }
}
