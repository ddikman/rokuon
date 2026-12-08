import AVFoundation

/// What the system's AAC encoder takes, for the two places that write AAC: the recorder's M4A and the converter's M4A
/// (AAC). The rules are here once so that the app does one thing; what each does when they have no answer is its own.
///
/// The encoder writes only the sample rates of the MPEG-4 standard, and each rate and channel count has a list of bit
/// rates of its own. A rate or bit rate that is not on its list fails when the file is made, which is too late for a
/// recording to start or a conversion to be saved. So the settings are chosen from what it takes.
public enum AACEncoding {
    /// The rates the encoder writes, from 8 to 48 kHz.
    public static let sampleRates: [Double] = [8_000, 11_025, 12_000, 16_000, 22_050, 24_000, 32_000, 44_100, 48_000]

    /// The highest of `sampleRates`. Nothing is written faster.
    public static let highestSampleRate = 48_000.0

    /// The lowest rate the encoder writes that is not below `rate`, which is `rate` itself when AAC has it: a source
    /// resampled to it loses nothing. The highest rate for anything above them all, and for a `rate` that is not a
    /// number, since nothing is below that.
    public static func sampleRate(atLeast rate: Double) -> Double {
        sampleRates.first { $0 >= rate } ?? highestSampleRate
    }

    /// The bit rates the system's encoder takes for `channels` at `sampleRate`, or `nil` when it cannot say. Asking
    /// makes a converter in memory: it needs no microphone and writes nothing.
    public static func acceptedBitRates(sampleRate: Double, channels: Int) -> [Int]? {
        guard
            channels > 0,
            let channelCount = AVAudioChannelCount(exactly: channels),
            let input = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: sampleRate,
                channels: channelCount,
                interleaved: false,
            ),
            let output = AVAudioFormat(settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channels,
            ]),
            let converter = AVAudioConverter(from: input, to: output)
        else {
            return nil
        }
        return converter.applicableEncodeBitRates?.map(\.intValue)
    }

    /// The highest bit rate in `accepted` that is not above `wanted`, which is `wanted` itself when the encoder takes
    /// it. `nil` when there is none: when the encoder takes nothing at or below `wanted`, and when it could not be asked
    /// (`accepted` is `nil` or empty). No number is guessed and none above `wanted` is chosen; what to do without an
    /// answer is for the caller to settle.
    public static func bitRate(atMost wanted: Int, accepted: [Int]?) -> Int? {
        accepted?.filter { $0 <= wanted }.max()
    }
}
