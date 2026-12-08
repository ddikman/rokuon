import SwiftUI

/// A one-point rule across the width it is given, in the hairline colour.
public struct Hairline: View {
    public init() {}

    public var body: some View {
        Rectangle()
            .fill(Theme.Palette.hairline)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
