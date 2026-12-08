import SwiftUI

/// A thin capsule bar that fills with lime from the left, for progress that runs from 0 to 1.
public struct ProgressCapsule: View {
    private let fraction: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(fraction: Double) {
        self.fraction = fraction.isNaN ? 0 : min(max(fraction, 0), 1)
    }

    public var body: some View {
        Capsule(style: .circular)
            .fill(Theme.Palette.hairline)
            .frame(height: Theme.Spacing.xs)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule(style: .circular)
                        .fill(Theme.Palette.accent)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: Theme.Motion.quick), value: fraction)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Progress")
            .accessibilityValue("\(Int((fraction * 100).rounded())) percent")
    }
}
