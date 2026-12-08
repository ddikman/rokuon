/// One block of a pixel drawing, by its column and row counted from the top left.
public nonisolated struct PixelCell: Hashable, Sendable {
    public let column: Int
    public let row: Int
}

/// The pure part of the pixel glyph: reading a drawing written as text.
public nonisolated enum PixelGlyphMath {
    /// The blocks of a drawing: an `X` is a block and every other character is empty. Rows may differ in length.
    public static func cells(_ rows: [String]) -> Set<PixelCell> {
        var cells: Set<PixelCell> = []
        for (row, line) in rows.enumerated() {
            for (column, character) in line.enumerated() where character == "X" {
                cells.insert(PixelCell(column: column, row: row))
            }
        }
        return cells
    }
}
