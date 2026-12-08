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

    /// The two colours of a lit meter: lime up to the clip blocks, coral from there on.
    @Test(
        arguments: [
            (level: Float(0), blocks: 24, accent: 0..<0, clip: 22..<22),
            (level: Float(0.5), blocks: 24, accent: 0..<12, clip: 22..<22),
            (level: Float(22) / 24, blocks: 24, accent: 0..<22, clip: 22..<22),
            (level: Float(23) / 24, blocks: 24, accent: 0..<22, clip: 22..<23),
            (level: Float(1), blocks: 24, accent: 0..<22, clip: 22..<24),
            (level: Float.nan, blocks: 24, accent: 0..<0, clip: 22..<22),
            (level: Float(1), blocks: 10, accent: 0..<8, clip: 8..<10),
            (level: Float(1), blocks: 2, accent: 0..<0, clip: 0..<2),
            (level: Float(1), blocks: 1, accent: 0..<0, clip: 0..<1),
            (level: Float(1), blocks: 0, accent: 0..<0, clip: 0..<0),
            (level: Float(1), blocks: -3, accent: 0..<0, clip: 0..<0),
        ]
    )
    func litRanges(level: Float, blocks: Int, accent: Range<Int>, clip: Range<Int>) {
        let ranges = BlockMeterMath.litRanges(level: level, blocks: blocks)
        #expect(ranges.accent == accent)
        #expect(ranges.clip == clip)
    }

    @Test func theTwoColoursCoverTheLitBlocksAndAgreeWithIsClipBlock() {
        for blocks in 0...30 {
            for step in 0...20 {
                let level = Float(step) / 20
                let lit = BlockMeterMath.litBlocks(level: level, blocks: blocks)
                let ranges = BlockMeterMath.litRanges(level: level, blocks: blocks)
                #expect(Set(ranges.accent).union(ranges.clip) == Set(0..<lit), "level \(level), \(blocks) blocks")
                #expect(Set(ranges.accent).isDisjoint(with: ranges.clip))
                #expect(ranges.accent.allSatisfy { !BlockMeterMath.isClipBlock(index: $0, blocks: blocks) })
                #expect(ranges.clip.allSatisfy { BlockMeterMath.isClipBlock(index: $0, blocks: blocks) })
            }
        }
    }

    @Test func aNegativeBlockCountDrawsNothingInsteadOfTrapping() {
        _ = BlockMeter(level: 0.5, blocks: -3).body
    }

    @Test func clipBlocksFollowTheBlockCount() {
        #expect(BlockMeterMath.isClipBlock(index: 8, blocks: 10))
        #expect(BlockMeterMath.isClipBlock(index: 9, blocks: 10))
        #expect(!BlockMeterMath.isClipBlock(index: 7, blocks: 10))
        #expect(!BlockMeterMath.isClipBlock(index: 10, blocks: 10), "past the last block is not a block")
    }
}
