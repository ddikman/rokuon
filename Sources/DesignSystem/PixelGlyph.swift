import SwiftUI

/// One block of a pixel drawing, by its column and row counted from the top left.
public nonisolated struct PixelCell: Hashable, Sendable {
    public let column: Int
    public let row: Int

    public init(column: Int, row: Int) {
        self.column = column
        self.row = row
    }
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

/// A drawing made of square blocks, written as rows of text: `X` is a block and anything else is empty.
///
///     PixelGlyph(["X.X", ".XX"], cell: 8)
///
/// Blocks that touch merge into one rounded blob, like the Greycastle hero art: outer corners are round and the seams
/// between neighbours are filled. Where two blocks meet only at a corner they stay joined by a narrow neck.
public struct PixelGlyph: View {
    private let cells: Set<PixelCell>
    private let columns: Int
    private let rowCount: Int
    private let cell: CGFloat
    private let color: Color

    public init(_ rows: [String], cell: CGFloat = 8, color: Color = Theme.Palette.textPrimary) {
        self.cells = PixelGlyphMath.cells(rows)
        self.columns = rows.map(\.count).max() ?? 0
        self.rowCount = rows.count
        self.cell = cell
        self.color = color
    }

    public var body: some View {
        PixelBlobShape(cells: cells, cell: cell)
            .fill(color)
            .frame(width: CGFloat(columns) * cell, height: CGFloat(rowCount) * cell)
            .accessibilityHidden(true)
    }
}

/// Pixel drawings for `PixelGlyph`.
public nonisolated enum PixelArt {
    /// A sound wave of block bars, for an empty list. Neighbouring bars of different heights merge into one blob.
    public static let emptyState: [String] = [
        "......X......",
        "....XXX.X....",
        "..X.XXX.XXX..",
        "X.X.XXX.XXX.X",
        "..X.XXX.XXX..",
        "....XXX.X....",
        "......X......",
    ]

    /// A small block motif for the title strip, to sit beside the name.
    public static let mark: [String] = [
        ".XX",
        "XX.",
    ]
}

/// The outline of a pixel drawing, built from its blocks.
///
/// The rules come from the hero art on the Greycastle homepage, measured on its screenshot: every corner of the
/// outline is rounded with a radius of a quarter of a block, inner corners as well as outer ones.
///
/// - A block rounds a corner when nothing touches it there: no block beside it on either side of that corner and none
///   diagonally. A block that touches another at a corner only keeps its square corner, which is what leaves the neck.
/// - An empty cell with a block on both sides of one of its corners is rounded there too, by filling the gap between
///   the corner and the arc. That is the inner seam, and it is why a diagonal pair of blocks is joined by a neck.
///
/// Everything goes into one path, drawn in one direction, so no seam shows between neighbouring blocks.
nonisolated struct PixelBlobShape: Shape {
    let cells: Set<PixelCell>
    let cell: CGFloat

    /// The corner radius as a fraction of the block: 18 px on the 72 px blocks of the reference.
    static let radiusRatio: CGFloat = 0.25

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = cell * Self.radiusRatio
        // Sorted, so the path (and with it the antialiasing) is the same on every run; a Set's order is not.
        let blocks = cells.sorted { ($0.row, $0.column) < ($1.row, $1.column) }

        for block in blocks {
            let (column, row) = (block.column, block.row)
            let up = has(column, row - 1)
            let down = has(column, row + 1)
            let left = has(column - 1, row)
            let right = has(column + 1, row)
            addBlock(
                to: &path,
                frame: CGRect(
                    x: rect.minX + CGFloat(column) * cell,
                    y: rect.minY + CGFloat(row) * cell,
                    width: cell,
                    height: cell,
                ),
                radius: radius,
                roundsTopLeft: !up && !left && !has(column - 1, row - 1),
                roundsTopRight: !up && !right && !has(column + 1, row - 1),
                roundsBottomRight: !down && !right && !has(column + 1, row + 1),
                roundsBottomLeft: !down && !left && !has(column - 1, row + 1),
            )
        }

        // Every grid point where an empty cell has a block on both sides of its corner gets a fillet in that cell.
        let lastColumn = (blocks.map(\.column).max() ?? -1) + 1
        let lastRow = (blocks.map(\.row).max() ?? -1) + 1
        for row in 0...max(lastRow, 0) {
            for column in 0...max(lastColumn, 0) {
                let topLeft = has(column - 1, row - 1)
                let topRight = has(column, row - 1)
                let bottomLeft = has(column - 1, row)
                let bottomRight = has(column, row)
                let point = CGPoint(x: rect.minX + CGFloat(column) * cell, y: rect.minY + CGFloat(row) * cell)
                if !topLeft && topRight && bottomLeft { addFillet(to: &path, at: point, toward: (-1, -1), radius) }
                if !topRight && topLeft && bottomRight { addFillet(to: &path, at: point, toward: (1, -1), radius) }
                if !bottomLeft && topLeft && bottomRight { addFillet(to: &path, at: point, toward: (-1, 1), radius) }
                if !bottomRight && topRight && bottomLeft { addFillet(to: &path, at: point, toward: (1, 1), radius) }
            }
        }
        return path
    }

    private func has(_ column: Int, _ row: Int) -> Bool {
        cells.contains(PixelCell(column: column, row: row))
    }

    /// A square block, clockwise, with the named corners rounded.
    private func addBlock(
        to path: inout Path,
        frame: CGRect,
        radius: CGFloat,
        roundsTopLeft: Bool,
        roundsTopRight: Bool,
        roundsBottomRight: Bool,
        roundsBottomLeft: Bool,
    ) {
        let topLeft = CGPoint(x: frame.minX, y: frame.minY)
        let topRight = CGPoint(x: frame.maxX, y: frame.minY)
        let bottomRight = CGPoint(x: frame.maxX, y: frame.maxY)
        let bottomLeft = CGPoint(x: frame.minX, y: frame.maxY)

        path.move(to: roundsTopLeft ? CGPoint(x: frame.minX + radius, y: frame.minY) : topLeft)
        if roundsTopRight {
            path.addArc(tangent1End: topRight, tangent2End: bottomRight, radius: radius)
        } else {
            path.addLine(to: topRight)
        }
        if roundsBottomRight {
            path.addArc(tangent1End: bottomRight, tangent2End: bottomLeft, radius: radius)
        } else {
            path.addLine(to: bottomRight)
        }
        if roundsBottomLeft {
            path.addArc(tangent1End: bottomLeft, tangent2End: topLeft, radius: radius)
        } else {
            path.addLine(to: bottomLeft)
        }
        if roundsTopLeft {
            path.addArc(tangent1End: topLeft, tangent2End: topRight, radius: radius)
        } else {
            path.addLine(to: topLeft)
        }
        path.closeSubpath()
    }

    /// The sliver between a corner and the arc that would round it, in the empty cell that lies `direction` of the
    /// corner (`-1` is left or up, `1` is right or down). Drawn clockwise like the blocks.
    private func addFillet(
        to path: inout Path,
        at corner: CGPoint,
        toward direction: (x: CGFloat, y: CGFloat),
        _ radius: CGFloat,
    ) {
        let alongX = CGPoint(x: corner.x + direction.x * radius, y: corner.y)
        let alongY = CGPoint(x: corner.x, y: corner.y + direction.y * radius)
        path.move(to: corner)
        if direction.x * direction.y > 0 {
            path.addLine(to: alongX)
            path.addArc(tangent1End: corner, tangent2End: alongY, radius: radius)
        } else {
            path.addLine(to: alongY)
            path.addArc(tangent1End: corner, tangent2End: alongX, radius: radius)
        }
        path.closeSubpath()
    }
}
