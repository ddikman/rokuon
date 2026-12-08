import SwiftUI

/// Three small blocks that bounce like level bars: the marker of the track that is playing.
///
/// They stand still when `isAnimating` is false (paused) and when Reduce Motion is on, in a fixed pose.
public struct PlayingIndicator: View {
    private let isAnimating: Bool
    /// A moment to freeze the animation at, so a still picture can show it mid-bounce.
    private let frozenAt: TimeInterval?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isAnimating: Bool) {
        self.init(isAnimating: isAnimating, frozenAt: nil)
    }

    init(isAnimating: Bool, frozenAt: TimeInterval?) {
        self.isAnimating = isAnimating
        self.frozenAt = frozenAt
    }

    public var body: some View {
        let moves = isAnimating && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !moves || frozenAt != nil)) { context in
            let time = moves ? (frozenAt ?? context.date.timeIntervalSinceReferenceDate) : nil
            HStack(alignment: .bottom, spacing: Theme.Spacing.xxs) {
                ForEach(Array(Self.bars.enumerated()), id: \.offset) { _, bar in
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(Theme.Palette.accent)
                        .frame(width: Self.barWidth, height: Self.maxHeight * Self.height(of: bar, at: time))
                }
            }
            .frame(height: Self.maxHeight, alignment: .bottom)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isAnimating ? "Playing" : "Paused")
    }

    private static let barWidth: CGFloat = 3
    private static let maxHeight: CGFloat = 12

    /// For each bar: its rate in cycles per second, where in its cycle it starts, so the bars never move in step, and
    /// its height as a fraction of the full height when nothing moves.
    private static let bars: [(rate: Double, phase: Double, still: CGFloat)] = [
        (1.7, 0, 0.5), (2.3, 2.1, 1), (1.3, 4.2, 0.7),
    ]

    private static func height(
        of bar: (rate: Double, phase: Double, still: CGFloat),
        at time: TimeInterval?,
    ) -> CGFloat {
        guard let time else { return bar.still }
        return 0.3 + 0.7 * CGFloat((sin(time * bar.rate * 2 * .pi + bar.phase) + 1) / 2)
    }
}
