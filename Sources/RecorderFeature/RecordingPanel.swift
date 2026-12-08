import DesignSystem
import RokuonCore
import SwiftUI

/// What the window shows in place of the player while a recording is under way: the `RECORDING` label, the clock in
/// tenths of a second beside a dot that beats, the level meter, the name of the file, and the Stop button.
public struct RecordingPanel: View {
    /// The side of the record dot in points.
    private static let dotSide: CGFloat = 10

    private let model: RecorderModel
    private let onStop: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: RecorderModel, onStop: @escaping () -> Void) {
        self.model = model
        self.onStop = onStop
    }

    public var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            HStack(spacing: Theme.Spacing.s) {
                SectionLabel("RECORDING")
                Spacer(minLength: Theme.Spacing.m)
                dot
                Text(TimeFormat.clockTenths(model.elapsed))
                    .rokuonText(.monoLarge)
                    .accessibilityLabel("Elapsed time")
                    .accessibilityValue(TimeFormat.clockTenths(model.elapsed))
                    .accessibilityAddTraits(.updatesFrequently)
            }
            BlockMeter(level: model.level)
            if let fileName = model.currentFileName {
                Text(fileName)
                    .rokuonText(.caption, color: Theme.Palette.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("File name")
                    .accessibilityValue(fileName)
            }
            PillButton("Stop", systemImage: "stop.fill", kind: .recording, action: onStop)
                .disabled(model.status != .recording)
                .accessibilityLabel("Stop Recording")
        }
        .accessibilityElement(children: .contain)
    }

    /// The record dot. It beats with the clock, and holds still at full strength when Reduce Motion is on.
    private var dot: some View {
        Circle()
            .fill(Theme.Palette.recording)
            .frame(width: Self.dotSide, height: Self.dotSide)
            .opacity(reduceMotion ? 1 : RecordingPulse.opacity(at: model.elapsed))
            .accessibilityHidden(true)
    }
}
