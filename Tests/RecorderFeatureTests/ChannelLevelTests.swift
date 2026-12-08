import Testing

@testable import RecorderFeature

/// How the level of a connection's channels becomes the one number the meter shows. Pure: it reads no connection.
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
