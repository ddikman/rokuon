import SwiftUI

/// The type scale of spec section 4.1. Poppins for all UI text; the system monospaced font with tabular digits for
/// times, so a running clock does not jitter.
public nonisolated enum RokuonTextStyle: CaseIterable, Sendable {
    /// 22 pt SemiBold. The largest style, for a headline. Spec 4.1 defines it; only the gallery uses it so far.
    case display
    /// 16 pt SemiBold. Titles of panels and empty states.
    case title
    /// 13 pt Regular. Body text.
    case body
    /// 13 pt Medium. Row names, button titles, emphasis inside body text.
    case bodyStrong
    /// 11 pt Regular. Meta lines, chips, footers.
    case caption
    /// 10 pt SemiBold, uppercase, tracked 1.2 pt. Section labels; set in `accent` by `SectionLabel`.
    case label
    /// 12 pt monospaced, tabular digits. Elapsed and remaining time.
    case mono
    /// 28 pt monospaced, tabular digits. The recording clock.
    case monoLarge
}

nonisolated extension RokuonTextStyle {
    /// How a style's glyphs are drawn.
    enum Face: Sendable, Equatable {
        case poppins(PoppinsWeight)
        case monospaced
    }

    /// Point size.
    var size: CGFloat {
        switch self {
        case .display: 22
        case .title: 16
        case .body, .bodyStrong: 13
        case .caption: 11
        case .label: 10
        case .mono: 12
        case .monoLarge: 28
        }
    }

    var face: Face {
        switch self {
        case .display, .title, .label: .poppins(.semibold)
        case .bodyStrong: .poppins(.medium)
        case .body, .caption: .poppins(.regular)
        case .mono, .monoLarge: .monospaced
        }
    }

    /// Extra space between letters, in points.
    var tracking: CGFloat { self == .label ? 1.2 : 0 }

    /// Whether the text is set in capitals whatever it was written in.
    var isUppercase: Bool { self == .label }
}

extension Font {
    /// The font of a text style. Register the bundled fonts first with `Fonts.registerIfNeeded()`.
    public static func rokuon(_ style: RokuonTextStyle) -> Font {
        switch style.face {
        case .poppins(let weight):
            Fonts.poppins(weight, size: style.size)
        case .monospaced:
            .system(size: style.size, design: .monospaced).monospacedDigit()
        }
    }
}

extension View {
    /// Sets the text in a style and colour: its font, its tracking and its capitalisation.
    public func rokuonText(_ style: RokuonTextStyle, color: Color = Theme.Palette.textPrimary) -> some View {
        font(.rokuon(style))
            .tracking(style.tracking)
            .textCase(style.isUppercase ? .uppercase : nil)
            .foregroundStyle(color)
    }
}
