import SwiftUI

/// A short status message in a hairline outline, with an optional button for the one thing to do about it.
///
/// The button appears only when both `actionTitle` and `action` are given. It sits beside the message when they fit
/// on one line and under it when they do not.
public struct InlineNotice: View {
    private let message: String
    private let actionTitle: String?
    private let action: (() -> Void)?

    public init(_ message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        content
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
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

    @ViewBuilder private var content: some View {
        if let actionTitle, let action {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.m) {
                    text
                    Spacer(minLength: 0)
                    button(actionTitle, action)
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    text
                    button(actionTitle, action)
                }
            }
        } else {
            text
        }
    }

    private var text: some View {
        Text(message)
            .rokuonText(.body, color: Theme.Palette.textSecondary)
            .multilineTextAlignment(.leading)
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> some View {
        PillButton(title, kind: .secondary, isCompact: true, action: action)
    }
}
