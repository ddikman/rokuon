import SwiftUI

/// The pure part of the block meter: how many blocks a level lights, which of them mean clipping and which colour each
/// lit block is drawn in.
public nonisolated enum BlockMeterMath {
    /// How many blocks at the loud end mean clipping.
    private static let clipBlockCount = 2

    /// The number of blocks lit by `level`, from 0 (none) to 1 (all of `blocks`), rounded to the nearest block.
    /// A level outside 0...1 is clamped, and one that is not a number lights nothing.
    public static func litBlocks(level: Float, blocks: Int) -> Int {
        guard blocks > 0, !level.isNaN else { return 0 }
        let clamped = min(max(level, 0), 1)
        return Int((clamped * Float(blocks)).rounded())
    }

    /// Whether the block at `index` (0 is the quietest) is one of the last two, which turn coral when lit.
    public static func isClipBlock(index: Int, blocks: Int) -> Bool {
        index >= firstClipBlock(blocks: blocks) && index < blocks
    }

    /// The lit blocks in the two colours they are drawn in: lime from the quiet end up to the clip blocks, and coral
    /// for the lit clip blocks. Empty ranges for a level of 0, for a count of blocks that is not positive.
    static func litRanges(level: Float, blocks: Int) -> (accent: Range<Int>, clip: Range<Int>) {
        let lit = litBlocks(level: level, blocks: blocks)
        let clipStart = firstClipBlock(blocks: blocks)
        return (0..<min(lit, clipStart), clipStart..<max(lit, clipStart))
    }

    /// The index of the first clip block. A meter with fewer blocks than that has nothing but clip blocks.
    private static func firstClipBlock(blocks: Int) -> Int {
        max(blocks - clipBlockCount, 0)
    }
}

/// A row of square blocks that light up with the input level: lime, and coral for the last two when the level clips.
///
/// It fills the width it is given and is as tall as one block. `level` runs from 0 to 1, and a number of blocks below
/// zero is taken as zero, which draws nothing.
public struct BlockMeter: View {
    private let level: Float
    private let blocks: Int

    public init(level: Float, blocks: Int = 24) {
        self.level = level
        self.blocks = max(blocks, 0)
    }

    public var body: some View {
        let lit = BlockMeterMath.litRanges(level: level, blocks: blocks)
        ZStack {
            MeterBlocksShape(blocks: blocks, range: 0..<blocks).fill(Theme.Palette.hairline)
            MeterBlocksShape(blocks: blocks, range: lit.accent).fill(Theme.Palette.accent)
            MeterBlocksShape(blocks: blocks, range: lit.clip).fill(Theme.Palette.recording)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Input level")
        .accessibilityValue("\(Int((min(max(level.isNaN ? 0 : level, 0), 1) * 100).rounded())) percent")
    }
}

/// Some of the blocks of a meter, all the same size. Giving the lit and unlit blocks a shape each lets them share one
/// layout, so they always line up.
nonisolated struct MeterBlocksShape: Shape {
    let blocks: Int
    /// The blocks to draw, by index from the left.
    let range: Range<Int>

    private static let gap = Theme.Spacing.xxs
    /// The width of a block when the meter is not told how wide to be.
    private static let idealBlockSide: CGFloat = 12

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard blocks > 0 else { return path }
        let side = Self.side(forWidth: rect.width, blocks: blocks)
        let corner = CGSize(width: side * 0.25, height: side * 0.25)
        for index in range.clamped(to: 0..<blocks) {
            let frame = CGRect(
                x: rect.minX + CGFloat(index) * (side + Self.gap),
                y: rect.midY - side / 2,
                width: side,
                height: side,
            )
            path.addRoundedRect(in: frame, cornerSize: corner, style: .continuous)
        }
        return path
    }

    /// The meter is as tall as one block, so its height follows from its width.
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let width = proposal.width ?? CGFloat(blocks) * Self.idealBlockSide + CGFloat(max(blocks - 1, 0)) * Self.gap
        return CGSize(width: width, height: Self.side(forWidth: width, blocks: blocks))
    }

    private static func side(forWidth width: CGFloat, blocks: Int) -> CGFloat {
        guard blocks > 0 else { return 0 }
        return max((width - gap * CGFloat(blocks - 1)) / CGFloat(blocks), 0)
    }
}
