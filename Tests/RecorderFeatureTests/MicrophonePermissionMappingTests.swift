import AVFoundation
import Testing

@testable import RecorderFeature

/// What the system's authorisation status for the microphone means to the app. None of it touches a microphone: the
/// statuses are only enum cases, and nothing here reads the system's real status.
struct MicrophonePermissionMappingTests {
    @Test func notDeterminedMeansNotYetAsked() {
        #expect(MicrophonePermission(status: .notDetermined) == .undetermined)
    }

    @Test func authorizedMeansGranted() {
        #expect(MicrophonePermission(status: .authorized) == .granted)
    }

    @Test func deniedMeansDenied() {
        #expect(MicrophonePermission(status: .denied) == .denied)
    }

    /// A profile that forbids the microphone gives the person no way to allow it, which reads as denied.
    @Test func restrictedMeansDenied() {
        #expect(MicrophonePermission(status: .restricted) == .denied)
    }
}
