import SwiftUI

/// A faint grid of hairlines that fills the space it is given, like the one behind the Greycastle hero.
///
/// The lines are the `hairline` colour at 60 % opacity. Spec 4.2 asks for a faint grid, and the grid sits behind the
/// header's text and controls, whose outlines use the colour at full strength: at full strength the grid would be as
/// loud as they are.
public struct GridBackground: View {
    /// How much of the hairline colour the lines keep.
    private static let lineOpacity = 0.6

    private let cell: CGFloat

    public init(cell: CGFloat = 24) {
        self.cell = cell
    }

    public var body: some View {
        GridLinesShape(cell: cell)
            .stroke(Theme.Palette.hairline, lineWidth: 1)
            .opacity(Self.lineOpacity)
            .accessibilityHidden(true)
    }
}

/// Vertical and horizontal lines, one every `cell` points from the top left.
nonisolated struct GridLinesShape: Shape {
    let cell: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard cell > 0 else { return path }
        // Half a point in from each cell edge, so a one-point line fills whole pixels at 1x and at 2x.
        for x in stride(from: rect.minX + 0.5, through: rect.maxX, by: cell) {
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        for y in stride(from: rect.minY + 0.5, through: rect.maxY, by: cell) {
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}
