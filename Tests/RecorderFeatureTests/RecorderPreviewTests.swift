import RecorderFeature
import Testing

/// The recorder in each state it is drawn in, built from fakes. Nothing here starts an engine, and nothing presses a
/// button: the model of a preview opens no microphone and no System Settings.
struct RecorderPreviewTests {
    @Test func theDefaultIsTheRecordingOfTheSpec() {
        let model = RecorderModel.preview()
        #expect(model.status == .recording)
        #expect(model.isRecording)
        #expect(model.elapsed == 12.4)
        #expect(model.level == 0.6)
        #expect(model.currentFileName == "Recording 2026-12-08 at 14.32.10.wav")
        #expect(!model.needsMicrophoneAccess)
        #expect(model.errorMessage == nil)
    }

    @Test func eachValueCanBeChosen() {
        let model = RecorderModel.preview(
            status: .finishing,
            elapsed: 61.5,
            level: 0.25,
            fileName: "Take.m4a",
            needsMicrophoneAccess: false,
        )
        #expect(model.status == .finishing)
        #expect(model.isBusy)
        #expect(model.elapsed == 61.5)
        #expect(model.level == 0.25)
        #expect(model.currentFileName == "Take.m4a")
    }

    @Test func aFullLevelIsTheClippingScene() {
        #expect(RecorderModel.preview(level: 1).level == 1)
    }

    /// The meter takes 0 to 1, so a preview cannot be given a level the real model would never show.
    @Test func aLevelOffTheMeterIsKeptOnIt() {
        #expect(RecorderModel.preview(level: 1.7).level == 1)
        #expect(RecorderModel.preview(level: -0.4).level == 0)
    }

    /// An idle recorder has no clock, no level and no file, whatever the preview was asked for, so a preview is
    /// never a state the model could not be in.
    @Test func anIdleModelShowsNothingOfARecording() {
        let model = RecorderModel.preview(status: .idle)
        #expect(model.status == .idle)
        #expect(!model.isBusy)
        #expect(model.elapsed == 0)
        #expect(model.level == 0)
        #expect(model.currentFileName == nil)
    }

    @Test func theMicrophoneNoticeIsAStateOfItsOwn() {
        let model = RecorderModel.preview(status: .idle, needsMicrophoneAccess: true)
        #expect(model.needsMicrophoneAccess)
        #expect(model.status == .idle)
    }

    @Test func aPreviewHasAMicrophoneToChooseAndTheSystemDefaultSelected() {
        let model = RecorderModel.preview()
        #expect(model.devices.map(\.name) == ["MacBook Pro Microphone"])
        #expect(model.selectedDeviceName == "System Default")
        #expect(model.selectedDeviceID == nil)
        #expect(model.format == .wav)
    }

    /// Two previews do not share what was chosen in one of them.
    @Test func whatIsChosenInOnePreviewIsNotRememberedByTheNext() {
        let first = RecorderModel.preview()
        first.format = .m4a
        first.selectedDeviceID = "built-in"

        let second = RecorderModel.preview()

        #expect(second.format == .wav)
        #expect(second.selectedDeviceID == nil)
    }
}
