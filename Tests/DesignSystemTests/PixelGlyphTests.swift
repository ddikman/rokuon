import SwiftUI
import Testing

@testable import DesignSystem

struct PixelGlyphTests {
    @Test func cells() {
        let cells = PixelGlyphMath.cells(["X.X", ".X."])
        #expect(
            cells == [
                PixelCell(column: 0, row: 0),
                PixelCell(column: 2, row: 0),
                PixelCell(column: 1, row: 1),
            ]
        )
    }

    @Test func noRowsNoCells() {
        #expect(PixelGlyphMath.cells([]).isEmpty)
        #expect(PixelGlyphMath.cells(["", "..."]).isEmpty)
    }

    @Test func rowsOfUnequalLengthAreAccepted() {
        let cells = PixelGlyphMath.cells(["XX", "X", "..X"])
        #expect(
            cells == [
                PixelCell(column: 0, row: 0),
                PixelCell(column: 1, row: 0),
                PixelCell(column: 0, row: 1),
                PixelCell(column: 2, row: 2),
            ]
        )
    }

    @Test func onlyACapitalXIsABlock() {
        #expect(PixelGlyphMath.cells(["xX# 1X"]) == [PixelCell(column: 1, row: 0), PixelCell(column: 5, row: 0)])
    }
}

/// The outline of a drawing: where it is solid and where it is not. A cell is 10 points, so the corner radius is 2.5.
struct PixelBlobShapeTests {
    private let frame = CGRect(x: 0, y: 0, width: 60, height: 60)

    private func path(_ rows: [String]) -> Path {
        PixelBlobShape(cells: PixelGlyphMath.cells(rows), cell: 10).path(in: frame)
    }

    @Test func aLoneBlockHasRoundCorners() {
        let path = path(["X"])
        #expect(path.contains(CGPoint(x: 5, y: 5)))
        #expect(path.contains(CGPoint(x: 5, y: 0.3)), "the flat of an edge is solid")
        #expect(!path.contains(CGPoint(x: 0.3, y: 0.3)), "a corner is cut away")
        #expect(!path.contains(CGPoint(x: 9.7, y: 9.7)))
        #expect(!path.contains(CGPoint(x: 9.7, y: 0.3)))
        #expect(!path.contains(CGPoint(x: 0.3, y: 9.7)))
    }

    @Test func blocksSideBySideMergeIntoOneBlobWithoutASeam() {
        let path = path(["XX"])
        #expect(path.contains(CGPoint(x: 9.8, y: 0.3)), "the seam is filled right up to its corners")
        #expect(path.contains(CGPoint(x: 10.2, y: 0.3)))
        #expect(path.contains(CGPoint(x: 9.8, y: 9.7)))
        #expect(path.contains(CGPoint(x: 10.2, y: 9.7)))
        #expect(!path.contains(CGPoint(x: 0.3, y: 0.3)), "the outer corners are still round")
        #expect(!path.contains(CGPoint(x: 19.7, y: 9.7)))
    }

    @Test func anInnerCornerIsRoundedToo() {
        // An L: the empty cell at column 1, row 1 has a block above it and one to its left.
        let path = path(["XX", "X."])
        #expect(path.contains(CGPoint(x: 10.4, y: 10.4)), "the sliver in the inner corner is filled")
        #expect(!path.contains(CGPoint(x: 12.5, y: 12.5)), "inside the arc is empty")
        #expect(!path.contains(CGPoint(x: 15, y: 15)))
        #expect(!path.contains(CGPoint(x: 19.7, y: 19.7)))
    }

    @Test func blocksTouchingOnlyAtACornerStayJoinedByANeck() {
        let path = path(["X.", ".X"])
        #expect(path.contains(CGPoint(x: 9.7, y: 9.7)), "the corners that touch stay square")
        #expect(path.contains(CGPoint(x: 10.3, y: 10.3)))
        #expect(path.contains(CGPoint(x: 10.3, y: 9.7)), "the neck runs through the shared corner")
        #expect(path.contains(CGPoint(x: 9.7, y: 10.3)))
        #expect(
            !path.contains(CGPoint(x: 11.5, y: 8.5)),
            "the empty cells are rounded, which is what makes it a neck",
        )
        #expect(!path.contains(CGPoint(x: 8.5, y: 11.5)))
    }

    @Test func theDrawingFollowsTheRectItIsDrawnIn() {
        let path = PixelBlobShape(cells: PixelGlyphMath.cells(["X"]), cell: 10)
            .path(in: CGRect(x: 100, y: 50, width: 10, height: 10))
        #expect(path.contains(CGPoint(x: 105, y: 55)))
        #expect(!path.contains(CGPoint(x: 5, y: 5)))
    }

    @Test func noBlocksNoOutline() {
        #expect(path([]).isEmpty)
        #expect(path(["...", ".."]).isEmpty)
    }
}
