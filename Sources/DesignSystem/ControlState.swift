import SwiftUI

/// How an interactive control looks right now, apart from which control it is.
///
/// A live control works this out from the pointer, the keyboard focus and `isEnabled`. The gallery builds it by hand
/// instead, because an offscreen render cannot hover, press or focus anything and the states still have to be seen.
nonisolated struct ControlState: Equatable, Sendable {
    var isEnabled = true
    var isHovered = false
    var isPressed = false
    var isFocused = false

    static let rest = ControlState()
    static let hovered = ControlState(isHovered: true)
    static let pressed = ControlState(isHovered: true, isPressed: true)
    static let focused = ControlState(isFocused: true)
    static let disabled = ControlState(isEnabled: false)
}

/// The colours the states share between the pill and the round buttons, so the two families move together.
nonisolated extension ControlState {
    /// The fill of a solid control: `base` at rest, a touch lighter under the pointer, a touch darker when pressed.
    /// A disabled solid control goes flat grey instead.
    func solidFill(_ base: Color) -> Color {
        if !isEnabled {
            Theme.Palette.surfaceRaised
        } else if isPressed {
            base.mix(with: Theme.Palette.background, by: 0.2)
        } else if isHovered {
            base.mix(with: Theme.Palette.textPrimary, by: 0.18)
        } else {
            base
        }
    }

    /// The colour of text and icons on a solid control.
    func solidContent(_ base: Color) -> Color {
        isEnabled ? base : Theme.Palette.textDisabled
    }

    /// The fill of an outlined control: nothing at rest, a panel under the pointer, a raised one when pressed.
    var outlinedFill: Color {
        if !isEnabled {
            .clear
        } else if isPressed {
            Theme.Palette.surfaceRaised
        } else if isHovered {
            Theme.Palette.surface
        } else {
            .clear
        }
    }

    /// The outline of an outlined control: a hairline, which brightens under the pointer.
    var outlinedStroke: Color {
        isEnabled && (isHovered || isPressed) ? Theme.Palette.textMuted : Theme.Palette.hairline
    }

    /// The colour of text and icons on an outlined control: white, or `base` for a control that carries a colour of
    /// its own, such as the idle record button's dot. Muted when disabled, whatever the colour.
    func outlinedContent(_ base: Color = Theme.Palette.textPrimary) -> Color {
        isEnabled ? base : Theme.Palette.textDisabled
    }
}
