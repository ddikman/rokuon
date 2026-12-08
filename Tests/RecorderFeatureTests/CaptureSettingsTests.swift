import AVFoundation
import RecorderFeature
import RokuonTestSupport
import Testing

/// Every sample rate a microphone might report, and some it hardly would: any positive rate can arrive.
private nonisolated let everyRate: [Double] = [
    8_000, 11_025, 12_000, 16_000, 22_050, 24_000, 32_000, 37_800, 44_100, 48_000, 64_000, 88_200, 96_000, 176_400,
    192_000,
]

/// Each format at every rate with one and two channels.
private nonisolated let everySetting: [(RecordingFormat, Double, Int)] = RecordingFormat.allCases.flatMap { format in
    everyRate.flatMap { rate in [1, 2].map { (format, rate, $0) } }
}

struct CaptureSettingsTests {
    @Test func wav() {
        let settings = CaptureSettings.audioSettings(for: .wav, sampleRate: 48_000, channels: 1)

        #expect(settings[AVFormatIDKey] as? AudioFormatID == kAudioFormatLinearPCM)
        #expect(settings[AVLinearPCMBitDepthKey] as? Int == 16)
        #expect(settings[AVLinearPCMIsFloatKey] as? Bool == false)
        #expect(settings[AVLinearPCMIsBigEndianKey] as? Bool == false)
        #expect(settings[AVLinearPCMIsNonInterleaved] as? Bool == false)
        #expect(settings[AVSampleRateKey] as? Double == 48_000)
        #expect(settings[AVNumberOfChannelsKey] as? Int == 1)
        #expect(CaptureSettings.fileType(for: .wav) == .wav)
    }

    /// A WAV keeps the device's own rate and channels, whatever they are.
    @Test(arguments: [(44_100.0, 2), (96_000.0, 2), (16_000.0, 1)])
    func wavKeepsTheDevicesRateAndChannels(sampleRate: Double, channels: Int) {
        let settings = CaptureSettings.audioSettings(for: .wav, sampleRate: sampleRate, channels: channels)

        #expect(settings[AVSampleRateKey] as? Double == sampleRate)
        #expect(settings[AVNumberOfChannelsKey] as? Int == channels)
    }

    @Test func m4a() {
        let mono = CaptureSettings.audioSettings(for: .m4a, sampleRate: 48_000, channels: 1)
        #expect(mono[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
        #expect(mono[AVEncoderBitRateKey] as? Int == 128_000)
        #expect(mono[AVSampleRateKey] as? Double == 48_000)
        #expect(mono[AVNumberOfChannelsKey] as? Int == 1)

        let stereo = CaptureSettings.audioSettings(for: .m4a, sampleRate: 44_100, channels: 2)
        #expect(stereo[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
        #expect(stereo[AVEncoderBitRateKey] as? Int == 192_000)
        #expect(stereo[AVSampleRateKey] as? Double == 44_100)
        #expect(stereo[AVNumberOfChannelsKey] as? Int == 2)

        #expect(CaptureSettings.fileType(for: .m4a) == .m4a)
    }

    @Test func m4aAtAFastRateIsWrittenAt48Kilohertz() {
        let settings = CaptureSettings.audioSettings(for: .m4a, sampleRate: 96_000, channels: 2)

        #expect(settings[AVSampleRateKey] as? Double == 48_000)
    }

    // MARK: The sample rate of an M4A

    /// The device's own rate when AAC is written at it, otherwise the lowest rate AAC has that is not below it, and
    /// never above 48 kHz. The converter uses the same rule, so the app does one thing.
    @Test(arguments: [
        (8_000.0, 8_000.0), (11_025.0, 11_025.0), (12_000.0, 12_000.0), (16_000.0, 16_000.0),
        (22_050.0, 22_050.0), (24_000.0, 24_000.0), (32_000.0, 32_000.0), (44_100.0, 44_100.0),
        (48_000.0, 48_000.0), (7_000.0, 8_000.0), (9_000.0, 11_025.0), (13_000.0, 16_000.0),
        (37_800.0, 44_100.0), (44_101.0, 48_000.0), (64_000.0, 48_000.0), (88_200.0, 48_000.0),
        (96_000.0, 48_000.0), (176_400.0, 48_000.0), (192_000.0, 48_000.0),
    ])
    func m4aSampleRateIsOneAACHas(deviceRate: Double, expected: Double) {
        for channels in [1, 2] {
            let settings = CaptureSettings.audioSettings(for: .m4a, sampleRate: deviceRate, channels: channels)

            #expect(settings[AVSampleRateKey] as? Double == expected, "\(channels) channel(s)")
        }
    }

    // MARK: Settings the encoder takes

    /// The settings are what `AVCaptureAudioFileOutput` is given, and the file is written through the same encoder
    /// as `AVAudioFile`. A rate or bit rate it refuses would make a recording fail, so every one that can arrive must
    /// open a writer. No microphone is involved: the file is written, empty, in a temporary folder.
    @Test(arguments: everySetting)
    func everySettingOpensAWriter(format: RecordingFormat, sampleRate: Double, channels: Int) throws {
        let settings = CaptureSettings.audioSettings(for: format, sampleRate: sampleRate, channels: channels)
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let url = directory.url.appendingPathComponent("take.\(format.fileExtension)")

        let file = try AVAudioFile(forWriting: url, settings: settings)

        #expect(file.url == url)
    }

    /// The bit rates are the spec's: 128 kbps for one channel and 192 kbps for two. Where the encoder has not got
    /// the spec's, the one it takes is lower.
    @Test(arguments: everyRate, [1, 2])
    func m4aBitRateNeverExceedsTheSpec(sampleRate: Double, channels: Int) {
        let settings = CaptureSettings.audioSettings(for: .m4a, sampleRate: sampleRate, channels: channels)
        let spec = channels == 1 ? 128_000 : 192_000
        let bitRate = settings[AVEncoderBitRateKey] as? Int

        if let bitRate {
            #expect(bitRate <= spec)
        }
        if sampleRate == 44_100 || sampleRate == 48_000 {
            #expect(bitRate == spec)
        }
    }

    /// The system's encoder knows what it takes, and may take other things on another system, so this asks it: the bit
    /// rate is the spec's when the encoder lists it, and otherwise the highest it lists below it.
    @Test(arguments: everyRate, [1, 2])
    func m4aBitRateIsTheSpecsWhereTheEncoderTakesItAndOtherwiseTheHighestBelow(
        deviceRate: Double,
        channels: Int,
    ) throws {
        let settings = CaptureSettings.audioSettings(for: .m4a, sampleRate: deviceRate, channels: channels)
        let rate = try #require(settings[AVSampleRateKey] as? Double)
        let listed = try Self.bitRatesTheEncoderLists(sampleRate: rate, channels: channels)
        let spec = channels == 1 ? 128_000 : 192_000
        let expected = listed.contains(spec) ? spec : try #require(listed.filter { $0 < spec }.max())

        #expect(settings[AVEncoderBitRateKey] as? Int == expected)
    }

    /// What `AVAudioConverter` says an AAC encoder at `sampleRate` with `channels` takes.
    private static func bitRatesTheEncoderLists(sampleRate: Double, channels: Int) throws -> [Int] {
        let input = try #require(
            AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: sampleRate,
                channels: AVAudioChannelCount(channels),
                interleaved: false,
            )
        )
        let output = try #require(
            AVAudioFormat(settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channels,
            ])
        )
        let converter = try #require(AVAudioConverter(from: input, to: output))
        let rates = try #require(converter.applicableEncodeBitRates)
        return rates.map(\.intValue)
    }
}
