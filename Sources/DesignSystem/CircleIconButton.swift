import SwiftUI

/// A round button with just an SF Symbol, so it always needs a `label` for VoiceOver and the tooltip.
///
/// `plain` is an outlined circle, `accent` the lime one (the big play button) and `recording` the coral one.
/// `recordingOutline` is the idle record button: the plain ring with its symbol in the recording colour, so a
/// `circle.fill` symbol reads as a record dot. Like `PillButton`, it has a hover, pressed and disabled look and a lime
/// focus ring. Disable one with `.disabled(_:)`.
public struct CircleIconButton: View {
    public enum Size: Sendable {
        case small
        case regular
        case large

        /// The diameter in points.
        nonisolated var diameter: CGFloat {
            switch self {
            case .small: 28
            case .regular: 36
            case .large: 56
            }
        }

        /// The point size of the symbol.
        nonisolated var symbolSize: CGFloat {
            switch self {
            case .small: 12
            case .regular: 15
            case .large: 22
            }
        }
    }

    public enum Kind: Sendable {
        case plain
        case accent
        case recording
        /// The plain hairline ring with its symbol in the recording colour: the idle record button.
        case recordingOutline
    }

    private let systemImage: String
    private let label: String
    private let size: Size
    private let kind: Kind
    private let action: () -> Void
    @FocusState private var isFocused: Bool

    public init(
        systemImage: String,
        label: String,
        size: Size = .regular,
        kind: Kind = .plain,
        action: @escaping () -> Void,
    ) {
        self.systemImage = systemImage
        self.label = label
        self.size = size
        self.kind = kind
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
        }
        .buttonStyle(CircleIconButtonStyle(size: size, kind: kind, isFocused: isFocused))
        .focused($isFocused)
        .focusEffectDisabled()
        .accessibilityLabel(label)
        .help(label)
    }
}

/// Reads the live state of the button and hands it to the face.
private struct CircleIconButtonStyle: ButtonStyle {
    let size: CircleIconButton.Size
    let kind: CircleIconButton.Kind
    let isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        LiveFace(configuration: configuration, size: size, kind: kind, isFocused: isFocused)
    }

    /// A view of its own, because the hover state needs somewhere to live and a style cannot hold `@State`.
    private struct LiveFace: View {
        let configuration: ButtonStyleConfiguration
        let size: CircleIconButton.Size
        let kind: CircleIconButton.Kind
        let isFocused: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            CircleIconButtonFace(
                size: size,
                kind: kind,
                state: ControlState(
                    isEnabled: isEnabled,
                    isHovered: isHovered,
                    isPressed: configuration.isPressed,
                    isFocused: isFocused,
                ),
            ) {
                configuration.label
            }
            .onHover { isHovered = $0 }
        }
    }
}

/// How a round button looks in a given state. Separate from the button so the gallery can show every state.
struct CircleIconButtonFace<Icon: View>: View {
    let size: CircleIconButton.Size
    let kind: CircleIconButton.Kind
    let state: ControlState
    @ViewBuilder let icon: Icon
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        icon
            .font(.system(size: size.symbolSize, weight: .semibold))
            .foregroundStyle(kind.content(state))
            .frame(width: size.diameter, height: size.diameter)
            .background(Circle().fill(kind.fill(state)))
            .overlay(Circle().strokeBorder(kind.outline(state), lineWidth: 1))
            .overlay {
                if state.isFocused && state.isEnabled {
                    FocusRing(shape: Circle())
                }
            }
            .contentShape(Circle())
            .animation(reduceMotion ? nil : .easeOut(duration: Theme.Motion.quick), value: state)
    }

}

/// What each kind of round button looks like in a state, taken from `ControlState` like the pill buttons.
extension CircleIconButton.Kind {
    /// The fill behind the symbol.
    func fill(_ state: ControlState) -> Color {
        switch self {
        case .plain, .recordingOutline: state.outlinedFill
        case .accent: state.solidFill(Theme.Palette.accent)
        case .recording: state.solidFill(Theme.Palette.recording)
        }
    }

    /// The colour of the symbol.
    func content(_ state: ControlState) -> Color {
        switch self {
        case .plain: state.outlinedContent()
        case .recordingOutline: state.outlinedContent(Theme.Palette.recording)
        case .accent, .recording: state.solidContent(Theme.Palette.onAccent)
        }
    }

    /// The ring around the button. The solid kinds have none.
    func outline(_ state: ControlState) -> Color {
        switch self {
        case .plain, .recordingOutline: state.outlinedStroke
        case .accent, .recording: .clear
        }
    }
}
