import SwiftUI
import Testing

@testable import DesignSystem

/// The grid: one hairline every cell, from the top left.
struct GridLinesShapeTests {
    private func lines(cell: CGFloat, in rect: CGRect) -> (vertical: [CGFloat], horizontal: [CGFloat]) {
        var vertical: [CGFloat] = []
        var horizontal: [CGFloat] = []
        var start = CGPoint.zero
        GridLinesShape(cell: cell).path(in: rect)
            .forEach { element in
                switch element {
                case .move(to: let point):
                    start = point
                case .line(to: let point):
                    if start.x == point.x { vertical.append(start.x) } else { horizontal.append(start.y) }
                default:
                    break
                }
            }
        return (vertical, horizontal)
    }

    @Test func thereIsALineEveryCellInBothDirections() {
        let found = lines(cell: 24, in: CGRect(x: 0, y: 0, width: 72, height: 48))
        #expect(found.vertical == [0.5, 24.5, 48.5])
        #expect(found.horizontal == [0.5, 24.5])
    }

    @Test func linesFollowTheRectItIsDrawnIn() {
        let found = lines(cell: 10, in: CGRect(x: 100, y: 50, width: 25, height: 12))
        #expect(found.vertical == [100.5, 110.5, 120.5])
        #expect(found.horizontal == [50.5, 60.5])
    }

    @Test func aCellWithoutSizeDrawsNothing() {
        #expect(GridLinesShape(cell: 0).path(in: CGRect(x: 0, y: 0, width: 50, height: 50)).isEmpty)
        #expect(GridLinesShape(cell: -5).path(in: CGRect(x: 0, y: 0, width: 50, height: 50)).isEmpty)
    }
}
