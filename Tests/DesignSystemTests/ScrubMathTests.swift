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

/// The bar's own mapping: the thumb is 12 points wide and stays inside the bar, so its centre travels 6 points in from
/// each end and a click at the very end of the bar lands on the very end of the track.
struct ScrubBarTrackTests {
    @Test(
        arguments: [
            (x: CGFloat(0), width: CGFloat(200), fraction: 0.0),
            (x: CGFloat(6), width: CGFloat(200), fraction: 0.0),
            (x: CGFloat(100), width: CGFloat(200), fraction: 0.5),
            (x: CGFloat(194), width: CGFloat(200), fraction: 1.0),
            (x: CGFloat(200), width: CGFloat(200), fraction: 1.0),
            (x: CGFloat(150), width: CGFloat(12), fraction: 0.0),
            (x: CGFloat(5), width: CGFloat(4), fraction: 0.0),
        ]
    )
    func fractionAtX(x: CGFloat, width: CGFloat, fraction: Double) {
        #expect(ScrubBarTrack.fraction(atX: x, width: width) == fraction)
    }

    @Test func aQuarterOfTheTravelIsAQuarterOfTheTrack() {
        // 200 points wide, so the thumb's centre travels from 6 to 194: 188 points, and a quarter of it is 47.
        #expect(abs(ScrubBarTrack.fraction(atX: 6 + 47, width: 200) - 0.25) < 0.000_001)
    }
}

/// A drag across the bar: the thumb follows it and the seek happens when it ends. A disabled bar ignores it.
struct ScrubDragTests {
    @Test func aDragMovesTheThumbAndSeeksWhereItEnds() {
        var drag = ScrubDrag()
        #expect(drag.fraction == nil)
        drag.changed(toX: 100, width: 200, isEnabled: true)
        #expect(drag.fraction == 0.5)
        drag.changed(toX: 194, width: 200, isEnabled: true)
        #expect(drag.fraction == 1)
        #expect(drag.ended(atX: 6, width: 200, isEnabled: true) == 0)
        #expect(drag.fraction == nil, "the thumb goes back to the progress when the drag ends")
    }

    @Test func aDisabledBarNeverMovesItsThumb() {
        var drag = ScrubDrag()
        drag.changed(toX: 100, width: 200, isEnabled: false)
        #expect(drag.fraction == nil)
    }

    @Test func aDisabledBarNeverSeeks() {
        var drag = ScrubDrag()
        #expect(drag.ended(atX: 100, width: 200, isEnabled: false) == nil)
    }

    @Test func aBarDisabledInTheMiddleOfADragLetsGoWithoutSeeking() {
        var drag = ScrubDrag()
        drag.changed(toX: 100, width: 200, isEnabled: true)
        drag.changed(toX: 120, width: 200, isEnabled: false)
        #expect(drag.fraction == nil, "the thumb goes back to the progress at once")

        drag.changed(toX: 100, width: 200, isEnabled: true)
        #expect(drag.ended(atX: 150, width: 200, isEnabled: false) == nil)
        #expect(drag.fraction == nil)
    }
}
