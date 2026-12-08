/// The pure part of the block meter: how many blocks a level lights, and which of them mean clipping.
public nonisolated enum BlockMeterMath {
    /// The number of blocks lit by `level`, from 0 (none) to 1 (all of `blocks`), rounded to the nearest block.
    /// A level outside 0...1 is clamped, and one that is not a number lights nothing.
    public static func litBlocks(level: Float, blocks: Int) -> Int {
        guard blocks > 0, !level.isNaN else { return 0 }
        let clamped = min(max(level, 0), 1)
        return Int((clamped * Float(blocks)).rounded())
    }

    /// Whether the block at `index` (0 is the quietest) is one of the last two, which turn coral when lit.
    public static func isClipBlock(index: Int, blocks: Int) -> Bool {
        index >= max(blocks - 2, 0) && index < blocks
    }
}
