import SwiftUI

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
