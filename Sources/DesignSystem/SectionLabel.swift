import SwiftUI

/// A small lime label in capitals that names a part of a screen, such as `PLAYLIST` or `RECORDING`.
public struct SectionLabel: View {
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .rokuonText(.label, color: Theme.Palette.accent)
            .accessibilityAddTraits(.isHeader)
    }
}
