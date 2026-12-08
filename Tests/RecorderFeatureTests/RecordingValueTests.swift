import Foundation
import RecorderFeature
import Testing

struct RecordingFormatTests {
    @Test func namesAndExtensions() {
        #expect(RecordingFormat.allCases == [.wav, .m4a])
        #expect(RecordingFormat.wav.displayName == "WAV")
        #expect(RecordingFormat.m4a.displayName == "M4A")
        #expect(RecordingFormat.wav.fileExtension == "wav")
        #expect(RecordingFormat.m4a.fileExtension == "m4a")
    }

    /// The format is stored by its raw value, so a value written by one version can be read by the next.
    @Test func rawValuesAreTheStoredNames() throws {
        #expect(RecordingFormat.wav.rawValue == "wav")
        #expect(RecordingFormat.m4a.rawValue == "m4a")
        #expect(RecordingFormat.wav.id == "wav")
        #expect(RecordingFormat.m4a.id == "m4a")
        #expect(RecordingFormat(rawValue: "m4a") == .m4a)

        let data = try JSONEncoder().encode(RecordingFormat.m4a)
        #expect(try JSONDecoder().decode(RecordingFormat.self, from: data) == .m4a)
    }
}

struct RecordingErrorTests {
    @Test(
        arguments: [
            (RecordingError.noInputDevice, "No microphone was found."),
            (RecordingError.couldNotStart, "Couldn't start recording."),
            (RecordingError.interrupted, "Recording stopped because the microphone was disconnected."),
            (RecordingError.couldNotSave, "Couldn't save the recording."),
        ]
    )
    func messages(error: RecordingError, message: String) {
        #expect(error.errorDescription == message)
        #expect(error.localizedDescription == message)
    }
}

struct AudioInputDeviceTests {
    @Test func aDeviceIsKnownByItsId() {
        let device = AudioInputDevice(id: "usb", name: "USB Microphone")

        #expect(device.id == "usb")
        #expect(device.name == "USB Microphone")
        #expect(device == AudioInputDevice(id: "usb", name: "USB Microphone"))
        #expect(device != AudioInputDevice(id: "built-in", name: "USB Microphone"))
    }
}
