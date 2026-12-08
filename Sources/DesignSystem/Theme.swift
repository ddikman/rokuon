import SwiftUI

/// The design tokens of spec section 4.1: colour, spacing, radius and motion.
///
/// Every token is a constant, so the namespaces are `nonisolated`: a `Shape`, a `Layout` or a maths helper can read
/// them without hopping to the main actor. Feature code takes its colours, spacing, radii and durations from here and
/// never writes a literal.
public nonisolated enum Theme {
    /// The colour tokens. The UI is always dark, so none of them adapts to the system appearance.
    public nonisolated enum Palette {
        /// `#0A0A04`. The window.
        public static let background = Color(hex: 0x0A0A04)
        /// `#14140E`. Rows on hover, panels.
        public static let surface = Color(hex: 0x14140E)
        /// `#1C1C15`. Pressed and selected rows.
        public static let surfaceRaised = Color(hex: 0x1C1C15)
        /// `#43423B`. One-point separators, outlines and the grid.
        public static let hairline = Color(hex: 0x43423B)
        /// `#FFFFFF`. Titles and row names.
        public static let textPrimary = Color(hex: 0xFFFFFF)
        /// `#E0E0DE`. Body text.
        public static let textSecondary = Color(hex: 0xE0E0DE)
        /// `#91918D`. Meta lines, durations, the footer.
        public static let textMuted = Color(hex: 0x91918D)
        /// `#6C6A61`. Disabled controls and missing files.
        public static let textDisabled = Color(hex: 0x6C6A61)
        /// `#BAEE2B`. The primary button, progress, the playing marker and labels. Used sparingly.
        public static let accent = Color(hex: 0xBAEE2B)
        /// `#0A0A04`. Text and icons on `accent`.
        public static let onAccent = Color(hex: 0x0A0A04)
        /// `#FF5C4D`. The record dot and the recording state, nothing else.
        public static let recording = Color(hex: 0xFF5C4D)
    }

    /// The spacing scale in points.
    public nonisolated enum Spacing {
        public static let xxs: CGFloat = 2
        public static let xs: CGFloat = 4
        public static let s: CGFloat = 8
        public static let m: CGFloat = 12
        public static let l: CGFloat = 16
        public static let xl: CGFloat = 24
        public static let xxl: CGFloat = 32
    }

    /// Corner radii in points. Buttons and bars are capsules and have no radius token. Corners are continuous, but a
    /// capsule is drawn with `Capsule(style: .circular)`: stroked, a continuous one leaves stray tick marks at its ends.
    public nonisolated enum Radius {
        public static let chip: CGFloat = 6
        public static let row: CGFloat = 10
        public static let panel: CGFloat = 16
    }

    /// Animation durations in seconds. Animate with ease-out, and not at all when Reduce Motion is on.
    public nonisolated enum Motion {
        public static let quick: Double = 0.15
        public static let standard: Double = 0.25
    }
}

extension Color {
    /// An opaque sRGB colour from a 24-bit `0xRRGGBB` literal, for example `Color(hex: 0xBAEE2B)`.
    public nonisolated init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1,
        )
    }
}
