import RecorderFeature
import Testing

@testable import AppFeature

/// The Controls menu's recording item follows the recorder through the same phases as the record button: it offers to
/// stop while recording, and cannot be used while the recorder is between one state and the next.
struct RecordingCommandTests {
    @Test func idleOffersToStart() {
        let command = RecordingCommand(status: .idle)

        #expect(command.title == "Start Recording")
        #expect(command.isEnabled)
    }

    @Test func startingStillSaysStartAndWaits() {
        let command = RecordingCommand(status: .starting)

        #expect(command.title == "Start Recording")
        #expect(!command.isEnabled)
    }

    @Test func recordingOffersToStop() {
        let command = RecordingCommand(status: .recording)

        #expect(command.title == "Stop Recording")
        #expect(command.isEnabled)
    }

    @Test func finishingStillSaysStopAndWaits() {
        let command = RecordingCommand(status: .finishing)

        #expect(command.title == "Stop Recording")
        #expect(!command.isEnabled)
    }

    @Test(arguments: [RecorderModel.Status.idle, .starting, .recording, .finishing])
    func itAgreesWithTheRecordButtonOnWhenARecordingCanBeToggled(status: RecorderModel.Status) {
        // The button is enabled in exactly the two statuses `toggle()` acts on.
        let togglable = status == .idle || status == .recording

        #expect(RecordingCommand(status: status).isEnabled == togglable)
    }
}
