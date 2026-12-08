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
