import DesignSystem
import SwiftUI

/// The menu in the footer where the microphone and the format are chosen. Its label is a microphone, the name of the
/// microphone in use and a chevron; its items are the system's, with a check mark on the current choice.
///
/// It is disabled while a recording is starting, under way or finishing, so what is chosen cannot change under it.
public struct RecordingOptionsMenu: View {
    @Bindable private var model: RecorderModel
    @FocusState private var isFocused: Bool

    public init(model: RecorderModel) {
        self.model = model
    }

    public var body: some View {
        Menu {
            Section("Microphone") {
                Picker("Microphone", selection: microphone) {
                    Text("System Default").tag(String?.none)
                    ForEach(model.devices) { device in
                        Text(device.name).tag(String?.some(device.id))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            Section("Format") {
                Picker("Format", selection: $model.format) {
                    ForEach(RecordingFormat.allCases) { format in
                        Text(format.displayName).tag(format)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        } label: {
            OptionsLabel(deviceName: model.selectedDeviceName, isFocused: isFocused)
        }
        // The button menu style draws the label through a button style, so the tokens reach it. The borderless menu
        // style hands the label to AppKit instead, which keeps only the words and sets them in the system font and colour.
        .menuStyle(.button)
        .buttonStyle(OptionsMenuButtonStyle())
        .menuIndicator(.hidden)
        .focused($isFocused)
        .focusEffectDisabled()
        .fixedSize()
        .disabled(model.isBusy)
        .accessibilityLabel("Recording options")
        .accessibilityValue("\(model.selectedDeviceName), \(model.format.displayName)")
        .help("Recording options")
    }

    /// The check mark of the microphone list: the one in use, which is System Default (`nil`) when the one that was
    /// chosen is not connected. Choosing an item chooses it for good.
    private var microphone: Binding<String?> {
        Binding(
            get: { model.effectiveDeviceID },
            set: { model.selectedDeviceID = $0 },
        )
    }
}

/// Draws the label as it is. The label carries every state itself; the plain button style would also halve the opacity
/// of a disabled menu, on top of the disabled colour.
private struct OptionsMenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

/// The face of the menu: muted like the rest of the footer, white under the pointer, dimmer while it cannot be used,
/// and with the lime focus ring of the other controls when the keyboard is on it.
private struct OptionsLabel: View {
    let deviceName: String
    let isFocused: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Image(systemName: "mic")
                .font(.system(size: 12, weight: .semibold))
            Text(deviceName)
                .rokuonText(.caption, color: color)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
        }
        .foregroundStyle(color)
        .contentShape(Rectangle())
        .overlay {
            if isFocused && isEnabled {
                RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                    .strokeBorder(Theme.Palette.accent, lineWidth: 2)
                    .padding(-Theme.Spacing.xs)
                    .allowsHitTesting(false)
            }
        }
        .onHover { isHovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: Theme.Motion.quick), value: isHovered)
    }

    private var color: Color {
        if !isEnabled {
            Theme.Palette.textDisabled
        } else if isHovered {
            Theme.Palette.textPrimary
        } else {
            Theme.Palette.textMuted
        }
    }
}
