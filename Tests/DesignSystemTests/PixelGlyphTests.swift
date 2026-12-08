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
