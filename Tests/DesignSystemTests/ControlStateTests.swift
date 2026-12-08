import SwiftUI
import Testing

@testable import DesignSystem

/// The colours a button takes in each state. The two button families read them from `ControlState`, so these tests are
/// what keeps the pill, the round button and anything built later moving together.
struct ControlStateTests {
    private let accent = Theme.Palette.accent

    private func solid(_ state: ControlState) -> ResolvedColour { ResolvedColour(state.solidFill(accent)) }

    @Test func aSolidControlAtRestIsItsOwnColour() {
        #expect(solid(.rest) == ResolvedColour(accent))
    }

    @Test func aSolidControlIsLighterUnderThePointer() {
        #expect(solid(.hovered).brightness > solid(.rest).brightness)
    }

    @Test func aSolidControlIsDarkerWhenPressed() {
        #expect(solid(.pressed).brightness < solid(.rest).brightness)
    }

    @Test func aSolidControlStaysItsOwnColourWithKeyboardFocus() {
        #expect(solid(.focused) == solid(.rest), "focus is shown by the ring, not by the fill")
    }

    @Test func aDisabledSolidControlIsFlatGreyWithMutedContent() {
        #expect(solid(.disabled) == ResolvedColour(Theme.Palette.surfaceRaised))
        #expect(
            ResolvedColour(ControlState.disabled.solidContent(Theme.Palette.onAccent))
                == ResolvedColour(Theme.Palette.textDisabled)
        )
        #expect(
            ResolvedColour(ControlState.rest.solidContent(Theme.Palette.onAccent))
                == ResolvedColour(Theme.Palette.onAccent)
        )
    }

    @Test func aDisabledControlIgnoresTheState() {
        var hoveredAndDisabled = ControlState.disabled
        hoveredAndDisabled.isHovered = true
        hoveredAndDisabled.isPressed = true
        #expect(solid(hoveredAndDisabled) == ResolvedColour(Theme.Palette.surfaceRaised))
        #expect(hoveredAndDisabled.outlinedFill == .clear)
        #expect(ResolvedColour(hoveredAndDisabled.outlinedStroke) == ResolvedColour(Theme.Palette.hairline))
    }

    @Test func anOutlinedControlHasNoFillAtRest() {
        #expect(ControlState.rest.outlinedFill == .clear)
        #expect(ControlState.focused.outlinedFill == .clear)
    }

    @Test func anOutlinedControlGainsAPanelUnderThePointerAndARaisedOneWhenPressed() {
        #expect(ResolvedColour(ControlState.hovered.outlinedFill) == ResolvedColour(Theme.Palette.surface))
        #expect(ResolvedColour(ControlState.pressed.outlinedFill) == ResolvedColour(Theme.Palette.surfaceRaised))
    }

    @Test func theOutlineBrightensUnderThePointer() {
        #expect(ResolvedColour(ControlState.rest.outlinedStroke) == ResolvedColour(Theme.Palette.hairline))
        #expect(ResolvedColour(ControlState.hovered.outlinedStroke) == ResolvedColour(Theme.Palette.textMuted))
        #expect(ResolvedColour(ControlState.pressed.outlinedStroke) == ResolvedColour(Theme.Palette.textMuted))
    }

    @Test func outlinedContentIsWhiteUnlessDisabled() {
        #expect(ResolvedColour(ControlState.rest.outlinedContent) == ResolvedColour(Theme.Palette.textPrimary))
        #expect(ResolvedColour(ControlState.disabled.outlinedContent) == ResolvedColour(Theme.Palette.textDisabled))
    }

    @Test func pressingImpliesHovering() {
        #expect(ControlState.pressed.isHovered && ControlState.pressed.isPressed)
        #expect(!ControlState.hovered.isPressed)
    }
}
