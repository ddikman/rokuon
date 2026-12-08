import SwiftUI

/// A capsule button with a title and an optional SF Symbol.
///
/// `primary` is the lime call to action, `secondary` an outlined capsule, and `recording` the coral one for starting
/// and stopping a recording. All three have a hover, pressed and disabled look and, for keyboard users, a lime focus
/// ring. Disable one with `.disabled(_:)`.
public struct PillButton: View {
    public enum Kind: Sendable {
        case primary
        case secondary
        case recording
    }

    private let title: String
    private let systemImage: String?
    private let kind: Kind
    private let isCompact: Bool
    private let action: () -> Void
    @FocusState private var isFocused: Bool

    public init(_ title: String, systemImage: String? = nil, kind: Kind = .primary, action: @escaping () -> Void) {
        self.init(title, systemImage: systemImage, kind: kind, isCompact: false, action: action)
    }

    /// The compact size is for buttons inside another control, such as the action of a notice.
    init(_ title: String, systemImage: String? = nil, kind: Kind, isCompact: Bool, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.kind = kind
        self.isCompact = isCompact
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            PillButtonLabel(title: title, systemImage: systemImage)
        }
        .buttonStyle(PillButtonStyle(kind: kind, isCompact: isCompact, isFocused: isFocused))
        .focused($isFocused)
        .focusEffectDisabled()
    }
}

/// The title and symbol of a pill button. The face colours it, so it carries no colour of its own.
struct PillButtonLabel: View {
    let title: String
    let systemImage: String?

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
            }
            Text(title)
        }
    }
}

/// Reads the live state of the button and hands it to the face.
private struct PillButtonStyle: ButtonStyle {
    let kind: PillButton.Kind
    let isCompact: Bool
    let isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        LiveFace(configuration: configuration, kind: kind, isCompact: isCompact, isFocused: isFocused)
    }

    /// A view of its own, because the hover state needs somewhere to live and a style cannot hold `@State`.
    private struct LiveFace: View {
        let configuration: ButtonStyleConfiguration
        let kind: PillButton.Kind
        let isCompact: Bool
        let isFocused: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            PillButtonFace(
                kind: kind,
                state: ControlState(
                    isEnabled: isEnabled,
                    isHovered: isHovered,
                    isPressed: configuration.isPressed,
                    isFocused: isFocused,
                ),
                isCompact: isCompact,
            ) {
                configuration.label
            }
            .onHover { isHovered = $0 }
        }
    }
}

/// How a pill button looks in a given state. Separate from the button so the gallery can show every state.
struct PillButtonFace<Label: View>: View {
    let kind: PillButton.Kind
    let state: ControlState
    let isCompact: Bool
    @ViewBuilder let label: Label
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        label
            .rokuonText(.bodyStrong, color: content)
            .padding(.horizontal, isCompact ? Theme.Spacing.m : Theme.Spacing.l)
            .frame(minHeight: isCompact ? 28 : 36)
            .background(Capsule(style: .circular).fill(fill))
            .overlay(Capsule(style: .circular).strokeBorder(outline, lineWidth: 1))
            .overlay {
                if state.isFocused && state.isEnabled {
                    FocusRing(shape: Capsule(style: .circular))
                }
            }
            .contentShape(Capsule(style: .circular))
            .animation(reduceMotion ? nil : .easeOut(duration: Theme.Motion.quick), value: state)
    }

    private var fill: Color {
        switch kind {
        case .primary: state.solidFill(Theme.Palette.accent)
        case .recording: state.solidFill(Theme.Palette.recording)
        case .secondary: state.outlinedFill
        }
    }

    private var content: Color {
        switch kind {
        case .primary, .recording: state.solidContent(Theme.Palette.onAccent)
        case .secondary: state.outlinedContent
        }
    }

    /// Solid buttons need no outline; it is only there to keep every kind the same size.
    private var outline: Color {
        kind == .secondary ? state.outlinedStroke : .clear
    }
}

/// The keyboard focus ring: a lime outline of the control's own shape, just outside it.
struct FocusRing<S: InsettableShape>: View {
    let shape: S

    var body: some View {
        shape
            .strokeBorder(Theme.Palette.accent, lineWidth: 2)
            .padding(-Theme.Spacing.xs)
            .allowsHitTesting(false)
    }
}
