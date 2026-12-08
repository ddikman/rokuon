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
        #expect(ResolvedColour(ControlState.rest.outlinedContent()) == ResolvedColour(Theme.Palette.textPrimary))
        #expect(ResolvedColour(ControlState.disabled.outlinedContent()) == ResolvedColour(Theme.Palette.textDisabled))
    }

    @Test func outlinedContentCanCarryAColourOfItsOwn() {
        let recording = ResolvedColour(Theme.Palette.recording)
        for state in [ControlState.rest, .hovered, .pressed, .focused] {
            #expect(ResolvedColour(state.outlinedContent(Theme.Palette.recording)) == recording)
        }
        #expect(
            ResolvedColour(ControlState.disabled.outlinedContent(Theme.Palette.recording))
                == ResolvedColour(Theme.Palette.textDisabled),
            "a disabled control is muted whatever colour it carries",
        )
    }

    @Test func pressingImpliesHovering() {
        #expect(ControlState.pressed.isHovered && ControlState.pressed.isPressed)
        #expect(!ControlState.hovered.isPressed)
    }
}

/// The round button's kinds, each in every state. `recordingOutline` is the idle record button: the plain ring, with its
/// symbol in the recording colour.
struct CircleIconButtonKindTests {
    private nonisolated static let states: [ControlState] = [.rest, .hovered, .pressed, .focused, .disabled]
    private let recording = ResolvedColour(Theme.Palette.recording)

    private func fill(_ kind: CircleIconButton.Kind, _ state: ControlState) -> ResolvedColour {
        ResolvedColour(kind.fill(state))
    }

    private func outline(_ kind: CircleIconButton.Kind, _ state: ControlState) -> ResolvedColour {
        ResolvedColour(kind.outline(state))
    }

    private func content(_ kind: CircleIconButton.Kind, _ state: ControlState) -> ResolvedColour {
        ResolvedColour(kind.content(state))
    }

    @Test(arguments: states)
    func theIdleRecordButtonHasTheRingAndTheFillOfAPlainOne(state: ControlState) {
        #expect(fill(.recordingOutline, state) == fill(.plain, state))
        #expect(outline(.recordingOutline, state) == outline(.plain, state))
    }

    @Test func theIdleRecordButtonDrawsItsSymbolInTheRecordingColour() {
        for state in [ControlState.rest, .hovered, .pressed, .focused] {
            #expect(content(.recordingOutline, state) == recording)
        }
    }

    @Test func aDisabledIdleRecordButtonLooksLikeADisabledPlainOne() {
        #expect(content(.recordingOutline, .disabled) == content(.plain, .disabled))
        #expect(content(.recordingOutline, .disabled) == ResolvedColour(Theme.Palette.textDisabled))
        #expect(fill(.recordingOutline, .disabled) == fill(.plain, .disabled))
        #expect(outline(.recordingOutline, .disabled) == outline(.plain, .disabled))
    }

    @Test func hoverAndPressedStillShowOnTheIdleRecordButton() {
        let kind = CircleIconButton.Kind.recordingOutline
        #expect(fill(kind, .hovered) != fill(kind, .rest) || outline(kind, .hovered) != outline(kind, .rest))
        #expect(fill(kind, .pressed) != fill(kind, .hovered), "pressed is deeper than hovered")
        #expect(outline(kind, .hovered) != outline(kind, .rest), "the ring brightens under the pointer")
    }

    @Test func aPlainButtonIsAnOutlinedCircleWithAWhiteSymbol() {
        #expect(fill(.plain, .rest) == ResolvedColour(.clear))
        #expect(outline(.plain, .rest) == ResolvedColour(Theme.Palette.hairline))
        #expect(content(.plain, .rest) == ResolvedColour(Theme.Palette.textPrimary))
    }

    @Test(arguments: [CircleIconButton.Kind.accent, .recording])
    func aSolidKindHasNoRingAndADarkSymbol(kind: CircleIconButton.Kind) {
        for state in [ControlState.rest, .hovered, .pressed, .focused] {
            #expect(outline(kind, state) == ResolvedColour(.clear))
            #expect(content(kind, state) == ResolvedColour(Theme.Palette.onAccent))
        }
        #expect(fill(kind, .disabled) == ResolvedColour(Theme.Palette.surfaceRaised))
    }

    @Test func theSolidKindsAreTheirOwnColourAtRest() {
        #expect(fill(.accent, .rest) == ResolvedColour(Theme.Palette.accent))
        #expect(fill(.recording, .rest) == recording)
    }
}
