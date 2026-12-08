import DesignSystem
import Testing

@testable import RecorderFeature

/// What the record button shows and whether it can be pressed, for each status of the recorder.
struct RecordButtonLookTests {
    @Test func idleIsTheRingWithTheRecordDot() {
        let look = RecordButtonLook(status: .idle)
        #expect(look.systemImage == "circle.fill")
        #expect(look.label == "Start Recording")
        #expect(look.kind == .recordingOutline)
        #expect(look.isEnabled)
    }

    @Test func recordingIsTheSolidStopButton() {
        let look = RecordButtonLook(status: .recording)
        #expect(look.systemImage == "stop.fill")
        #expect(look.label == "Stop Recording")
        #expect(look.kind == .recording)
        #expect(look.isEnabled)
    }

    /// Between the press and the recording, and between the stop and the saved file, a second press would do
    /// nothing useful, so the button waits.
    @Test(arguments: [RecorderModel.Status.starting, .finishing])
    func startingAndFinishingAreDisabled(status: RecorderModel.Status) {
        #expect(!RecordButtonLook(status: status).isEnabled)
    }

    @Test func startingStillOffersToStart() {
        let look = RecordButtonLook(status: .starting)
        #expect(look.label == "Start Recording")
        #expect(look.kind == .recordingOutline)
    }

    /// The button the person pressed to stop stays a stop button until the file is saved, so it does not flicker back.
    @Test func finishingStillLooksLikeStopping() {
        let look = RecordButtonLook(status: .finishing)
        #expect(look.label == "Stop Recording")
        #expect(look.kind == .recording)
    }
}
