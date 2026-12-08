import SwiftUI

/// What a list or panel shows when it has nothing in it: a block drawing, a title and a line that says what to do.
/// It centres itself in the space it is given.
public struct EmptyState: View {
    private let title: String
    private let message: String

    public init(title: String, message: String) {
        self.title = title
        self.message = message
    }

    public var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            PixelGlyph(PixelArt.emptyState, cell: 10)
            VStack(spacing: Theme.Spacing.xs) {
                Text(title)
                    .rokuonText(.title)
                Text(message)
                    .rokuonText(.body, color: Theme.Palette.textMuted)
            }
            .multilineTextAlignment(.center)
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}
