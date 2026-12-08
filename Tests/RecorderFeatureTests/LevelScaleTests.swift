import RecorderFeature
import Testing

struct LevelScaleTests {
    /// Minus 60 dB and below is silence on the meter, 0 dB and above is full scale, and the decibels in between are
    /// spread evenly.
    @Test(
        arguments: [
            (Float(-60), Float(0)),
            (Float(0), Float(1)),
            (Float(-30), Float(0.5)),
            (Float(-120), Float(0)),
            (Float(6), Float(1)),
            (-Float.infinity, Float(0)),
            (Float.infinity, Float(1)),
            (Float.nan, Float(0)),
        ]
    )
    func normalized(decibels: Float, expected: Float) {
        #expect(LevelScale.normalized(decibels: decibels) == expected)
    }
}
