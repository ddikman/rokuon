import CoreGraphics
import Testing

@testable import DesignSystem

struct ScrubMathTests {
    @Test(
        arguments: [
            (x: CGFloat(-10), width: CGFloat(200), fraction: 0.0),
            (x: CGFloat(0), width: CGFloat(200), fraction: 0.0),
            (x: CGFloat(100), width: CGFloat(200), fraction: 0.5),
            (x: CGFloat(200), width: CGFloat(200), fraction: 1.0),
            (x: CGFloat(250), width: CGFloat(200), fraction: 1.0),
            (x: CGFloat(50), width: CGFloat(0), fraction: 0.0),
            (x: CGFloat(50), width: CGFloat(-20), fraction: 0.0),
        ]
    )
    func fraction(x: CGFloat, width: CGFloat, fraction: Double) {
        #expect(ScrubMath.fraction(forX: x, width: width) == fraction)
    }
}
