import SwiftUI

/// A question in a hairline outline: a title, a line that explains it and two answers to choose between.
///
/// The primary answer is the lime button and comes first; the secondary one is outlined. The notice holds no state and
/// neither button closes it, so whoever shows it takes it away in the closure it passes. The buttons sit side by side
/// when they fit on one line and stacked, the primary above the secondary, when they do not.
public struct ChoiceNotice: View {
    private let title: String
    private let message: String
    private let primaryTitle: String
    private let secondaryTitle: String
    private let onPrimary: () -> Void
    private let onSecondary: () -> Void

    public init(
        title: String,
        message: String,
        primaryTitle: String,
        secondaryTitle: String,
        onPrimary: @escaping () -> Void,
        onSecondary: @escaping () -> Void,
    ) {
        self.title = title
        self.message = message
        self.primaryTitle = primaryTitle
        self.secondaryTitle = secondaryTitle
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Text(title)
                .rokuonText(.bodyStrong)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .rokuonText(.body, color: Theme.Palette.textSecondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.s) {
                    primaryButton
                    secondaryButton
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    primaryButton
                    secondaryButton
                }
            }
        }
        .padding(Theme.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                .fill(Theme.Palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                .strokeBorder(Theme.Palette.hairline, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private var primaryButton: some View {
        PillButton(primaryTitle, kind: .primary, isCompact: true, action: onPrimary)
    }

    private var secondaryButton: some View {
        PillButton(secondaryTitle, kind: .secondary, isCompact: true, action: onSecondary)
    }
}
