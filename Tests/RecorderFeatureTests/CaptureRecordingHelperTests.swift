import AVFoundation
import Testing

@testable import RecorderFeature

/// The small pure rules the live engine uses. None of them touches a microphone: the permission values are only
/// enum cases, and nothing here reads the system's real status.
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

struct ChannelLevelTests {
    /// A meter shows the loudest channel.
    @Test func theLoudestChannelCounts() {
        #expect(LevelScale.normalized(channelDecibels: [-60, -30]) == 0.5)
        #expect(LevelScale.normalized(channelDecibels: [-30, -60]) == 0.5)
        #expect(LevelScale.normalized(channelDecibels: [0, -60]) == 1)
    }

    @Test func oneChannelIsItsOwnLevel() {
        #expect(LevelScale.normalized(channelDecibels: [-45]) == 0.25)
    }

    @Test func noChannelsIsSilence() {
        #expect(LevelScale.normalized(channelDecibels: []) == 0)
    }

    /// A channel that reports no number counts as silence, and does not hide the other one.
    @Test func aChannelThatIsNotANumberIsSilence() {
        #expect(LevelScale.normalized(channelDecibels: [Float.nan]) == 0)
        #expect(LevelScale.normalized(channelDecibels: [Float.nan, -30]) == 0.5)
        #expect(LevelScale.normalized(channelDecibels: [-Float.infinity, -30]) == 0.5)
    }
}
