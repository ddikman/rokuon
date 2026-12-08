import SwiftUI

/// A round button with just an SF Symbol, so it always needs a `label` for VoiceOver and the tooltip.
///
/// `plain` is an outlined circle, `accent` the lime one (the big play button) and `recording` the coral one. Like
/// `PillButton`, it has a hover, pressed and disabled look and a lime focus ring. Disable one with `.disabled(_:)`.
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
            .foregroundStyle(content)
            .frame(width: size.diameter, height: size.diameter)
            .background(Circle().fill(fill))
            .overlay(Circle().strokeBorder(outline, lineWidth: 1))
            .overlay {
                if state.isFocused && state.isEnabled {
                    FocusRing(shape: Circle())
                }
            }
            .contentShape(Circle())
            .animation(reduceMotion ? nil : .easeOut(duration: Theme.Motion.quick), value: state)
    }

    private var fill: Color {
        switch kind {
        case .plain: state.outlinedFill
        case .accent: state.solidFill(Theme.Palette.accent)
        case .recording: state.solidFill(Theme.Palette.recording)
        }
    }

    private var content: Color {
        switch kind {
        case .plain: state.outlinedContent
        case .accent, .recording: state.solidContent(Theme.Palette.onAccent)
        }
    }

    private var outline: Color {
        kind == .plain ? state.outlinedStroke : .clear
    }
}
