import SwiftUI
import Testing

@testable import DesignSystem

struct BlockMeterMathTests {
    @Test(
        arguments: [
            (level: Float(0), blocks: 24, lit: 0),
            (level: Float(1), blocks: 24, lit: 24),
            (level: Float(0.5), blocks: 24, lit: 12),
            (level: Float(-1), blocks: 24, lit: 0),
            (level: Float(2), blocks: 24, lit: 24),
            (level: Float.nan, blocks: 24, lit: 0),
            (level: Float(0.02), blocks: 24, lit: 0),
            (level: Float(0.03), blocks: 24, lit: 1),
        ]
    )
    func litBlocks(level: Float, blocks: Int, lit: Int) {
        #expect(BlockMeterMath.litBlocks(level: level, blocks: blocks) == lit)
    }

    @Test func clipBlocks() {
        #expect(BlockMeterMath.isClipBlock(index: 22, blocks: 24))
        #expect(BlockMeterMath.isClipBlock(index: 23, blocks: 24))
        #expect(!BlockMeterMath.isClipBlock(index: 21, blocks: 24))
        #expect(!BlockMeterMath.isClipBlock(index: 0, blocks: 24))
    }

    @Test func clipBlocksFollowTheBlockCount() {
        #expect(BlockMeterMath.isClipBlock(index: 8, blocks: 10))
        #expect(BlockMeterMath.isClipBlock(index: 9, blocks: 10))
        #expect(!BlockMeterMath.isClipBlock(index: 7, blocks: 10))
        #expect(!BlockMeterMath.isClipBlock(index: 10, blocks: 10), "past the last block is not a block")
    }
}

/// The drawing of the blocks: the meter is a row of squares with a 2 point gap, as tall as one block.
struct MeterBlocksShapeTests {
    private let frame = CGRect(x: 0, y: 0, width: 94, height: 40)
    /// Sampled a little below the middle of the frame, because a block's path starts at the middle of its right edge
    /// and CoreGraphics' hit test is unreliable for a point level with a vertex.
    private let y: CGFloat = 21

    /// 94 wide with a 2 point gap and four blocks leaves 88 for the blocks: 22 points each, from y = 9 to y = 31.
    private func path(blocks: Int = 4, range: Range<Int>) -> Path {
        MeterBlocksShape(blocks: blocks, range: range).path(in: frame)
    }

    @Test func eachBlockInTheRangeIsDrawnAndNoOtherIsDrawn() {
        let path = path(range: 1..<3)
        #expect(!path.contains(CGPoint(x: 11, y: y)), "block 0 is not in the range")
        #expect(path.contains(CGPoint(x: 24 + 11, y: y)), "block 1 starts at 24")
        #expect(path.contains(CGPoint(x: 48 + 11, y: y)), "block 2 starts at 48")
        #expect(!path.contains(CGPoint(x: 72 + 11, y: y)), "block 3 is not in the range")
    }

    @Test func blocksAreSquareAndCentredInTheHeight() {
        let path = path(range: 0..<1)
        #expect(path.contains(CGPoint(x: 11, y: 10)), "a block is 22 points tall around the middle")
        #expect(path.contains(CGPoint(x: 11, y: 30)))
        #expect(!path.contains(CGPoint(x: 11, y: 8)))
        #expect(!path.contains(CGPoint(x: 11, y: 32)))
        #expect(path.contains(CGPoint(x: 0.5, y: y)), "and 22 points wide")
        #expect(path.contains(CGPoint(x: 21.5, y: y)))
        #expect(!path.contains(CGPoint(x: 22.5, y: y)))
    }

    @Test func blocksAreSeparatedByTheGap() {
        let path = path(range: 0..<2)
        #expect(path.contains(CGPoint(x: 21.5, y: y)))
        #expect(!path.contains(CGPoint(x: 23, y: y)), "the gap between block 0 and block 1")
        #expect(path.contains(CGPoint(x: 24.5, y: y)))
    }

    @Test func theCornersAreRounded() {
        let path = path(range: 0..<1)
        #expect(!path.contains(CGPoint(x: 0.5, y: 9.5)), "the top left corner of a block is cut away")
        #expect(path.contains(CGPoint(x: 11, y: 9.5)), "while the flat of the edge is not")
    }

    @Test func aRangeBeyondTheBlocksIsTrimmed() {
        let path = path(range: 2..<9)
        #expect(path.contains(CGPoint(x: 72 + 11, y: y)))
        #expect(path.boundingRect.maxX <= 94.001)
    }

    @Test func noBlocksNoOutline() {
        #expect(path(range: 0..<0).isEmpty)
        #expect(path(blocks: 0, range: 0..<4).isEmpty)
    }

    @Test func theMeterIsAsTallAsOneBlock() {
        let size = MeterBlocksShape(blocks: 4, range: 0..<4).sizeThatFits(ProposedViewSize(width: 94, height: nil))
        #expect(size.width == 94)
        #expect(abs(size.height - 22) < 0.000_001)
    }

    @Test func withoutAProposedWidthTheMeterIsMadeOfBlocksTwelvePointsWide() {
        // 24 blocks of 12 points and 23 gaps of 2.
        let size = MeterBlocksShape(blocks: 24, range: 0..<24).sizeThatFits(.unspecified)
        #expect(abs(size.width - 334) < 0.000_001)
        #expect(abs(size.height - 12) < 0.000_001)
    }
}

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
