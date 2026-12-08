import Testing

@testable import RecorderFeature

/// How the record dot beats, as a function of the recording clock.
struct RecordingPulseTests {
    @Test func theDotIsAtFullStrengthOnTheBeat() {
        #expect(abs(RecordingPulse.opacity(at: 0) - 1) < 0.0001)
        #expect(abs(RecordingPulse.opacity(at: RecordingPulse.period) - 1) < 0.0001)
    }

    @Test func theDotIsDimmestHalfWayBetweenBeats() {
        let opacity = RecordingPulse.opacity(at: RecordingPulse.period / 2)
        #expect(abs(opacity - RecordingPulse.dimmest) < 0.0001)
    }

    /// The beat stays between its floor and full strength, wherever the clock is.
    @Test(arguments: stride(from: 0.0, through: 5.0, by: 0.05).map { $0 })
    func theDotStaysVisible(elapsed: Double) {
        let opacity = RecordingPulse.opacity(at: elapsed)
        #expect(opacity >= RecordingPulse.dimmest - 0.0001)
        #expect(opacity <= 1.0001)
    }

    /// A dot that went all the way out would look like a recording that had stopped, so the floor of the beat is well
    /// above nothing.
    @Test func theDotNeverGoesOut() {
        #expect(RecordingPulse.dimmest >= 0.2)
        #expect(RecordingPulse.opacity(at: RecordingPulse.period / 2) >= 0.2)
    }

    @Test func theBeatRepeats() {
        let early = RecordingPulse.opacity(at: 0.31)
        let later = RecordingPulse.opacity(at: 0.31 + 7 * RecordingPulse.period)
        #expect(abs(early - later) < 0.0001)
    }

    /// The scenes show the clock at 0:12.4, and a picture of the recorder should show the dot at full strength.
    @Test func theClockOfThePreviewScenesIsOnTheBeat() {
        #expect(abs(RecordingPulse.opacity(at: 12.4) - 1) < 0.0001)
    }

    @Test func aClockThatIsNotANumberLeavesTheDotAtFullStrength() {
        #expect(RecordingPulse.opacity(at: .nan) == 1)
        #expect(RecordingPulse.opacity(at: .infinity) == 1)
    }

    @Test func aClockBelowZeroStillBeats() {
        let opacity = RecordingPulse.opacity(at: -0.3)
        #expect(opacity >= RecordingPulse.dimmest - 0.0001)
        #expect(opacity <= 1.0001)
    }
}
