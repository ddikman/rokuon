import Foundation
import RokuonCore
import RokuonTestSupport
import Testing

struct AudioFileInfoTests {
    /// What `AudioFileInfo.load` must report for a file `ToneFile` made of this kind.
    private static func expectation(
        for kind: ToneFile.Kind
    ) -> (formatName: String, bitDepth: Int?, isLossless: Bool) {
        switch kind {
        case .wav16: ("WAV", 16, true)
        case .wav24: ("WAV", 24, true)
        case .aiff16: ("AIFF", 16, true)
        case .m4aAAC: ("AAC", nil, false)
        case .appleLossless16: ("Apple Lossless", 16, true)
        case .appleLossless24: ("Apple Lossless", 24, true)
        case .flac16: ("FLAC", 16, true)
        case .flac24: ("FLAC", 24, true)
        }
    }

    @Test(arguments: ToneFile.Kind.allCases)
    func loadsEachToneKind(kind: ToneFile.Kind) throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let url = try ToneFile.make(kind, in: directory.url)

        let info = try AudioFileInfo.load(from: url)

        let expected = Self.expectation(for: kind)
        #expect(abs(info.duration - 1.0) < 0.1)
        #expect(info.sampleRate == 44_100)
        #expect(info.channelCount == 1)
        #expect(info.formatName == expected.formatName)
        #expect(info.bitDepth == expected.bitDepth)
        #expect(info.isLossless == expected.isLossless)
    }

    @Test func loadsTheMP3Fixture() throws {
        let mp3 = try AudioFileInfo.load(from: Fixture.mp3)
        #expect(mp3.formatName == "MP3")
        #expect(mp3.bitDepth == nil)
        #expect(!mp3.isLossless)
        #expect(mp3.sampleRate == 44_100)
        #expect(mp3.channelCount == 1)
        #expect(abs(mp3.duration - 1.0) < 0.1)
    }

    @Test(.enabled(if: Fixture.canDecode(try Fixture.oggVorbis), "this macOS cannot decode Ogg Vorbis"))
    func loadsTheOggVorbisFixture() throws {
        let ogg = try AudioFileInfo.load(from: Fixture.oggVorbis)
        #expect(ogg.formatName == "Ogg Vorbis")
        #expect(ogg.bitDepth == nil)
        #expect(!ogg.isLossless)
        #expect(ogg.sampleRate == 44_100)
        #expect(ogg.channelCount == 2)
        #expect(abs(ogg.duration - 1.0) < 0.1)
    }

    @Test(.enabled(if: Fixture.canDecode(try Fixture.opus), "this macOS cannot decode Opus"))
    func loadsTheOpusFixture() throws {
        let opus = try AudioFileInfo.load(from: Fixture.opus)
        #expect(opus.formatName == "Opus")
        #expect(opus.bitDepth == nil)
        #expect(!opus.isLossless)
        #expect(opus.sampleRate == 48_000)
        #expect(abs(opus.duration - 1.0) < 0.1)
    }

    /// Channel count and sample rate come from the file, not from defaults.
    @Test func loadsStereoAtAnotherSampleRate() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let url = try ToneFile.make(.wav16, duration: 2.5, sampleRate: 48_000, channels: 2, in: directory.url)

        let info = try AudioFileInfo.load(from: url)

        #expect(abs(info.duration - 2.5) < 0.01)
        #expect(info.sampleRate == 48_000)
        #expect(info.channelCount == 2)
    }

    @Test(
        arguments: [
            (44_100.0, 2, "MP3", "MP3 · 44.1 kHz · Stereo"),
            (48_000.0, 1, "WAV", "WAV · 48 kHz · Mono"),
            (22_050.0, 6, "FLAC", "FLAC · 22.05 kHz · 6 ch"),
            (8_000.0, 1, "AAC", "AAC · 8 kHz · Mono"),
            (96_000.0, 2, "WAV", "WAV · 96 kHz · Stereo"),
            (44_056.0, 2, "WAV", "WAV · 44.06 kHz · Stereo"),
        ]
    )
    func summary(sampleRate: Double, channelCount: Int, formatName: String, expected: String) {
        let info = AudioFileInfo(
            duration: 1,
            sampleRate: sampleRate,
            channelCount: channelCount,
            formatName: formatName,
            bitDepth: nil,
        )

        #expect(info.summary == expected)
    }

    @Test func isLosslessFollowsTheBitDepth() {
        let lossless = AudioFileInfo(duration: 1, sampleRate: 44_100, channelCount: 2, formatName: "WAV", bitDepth: 16)
        let lossy = AudioFileInfo(duration: 1, sampleRate: 44_100, channelCount: 2, formatName: "MP3", bitDepth: nil)

        #expect(lossless.isLossless)
        #expect(!lossy.isLossless)
    }

    @Test func loadRejectsGarbage() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }

        let fake = directory.url.appendingPathComponent("fake.mp3")
        try Data("This is a text file, not audio.\n".utf8).write(to: fake)
        #expect(throws: AudioFileError.unreadable("fake.mp3")) {
            try AudioFileInfo.load(from: fake)
        }

        let empty = directory.url.appendingPathComponent("empty.wav")
        try Data().write(to: empty)
        #expect(throws: AudioFileError.unreadable("empty.wav")) {
            try AudioFileInfo.load(from: empty)
        }

        let missing = directory.url.appendingPathComponent("missing.flac")
        #expect(throws: AudioFileError.unreadable("missing.flac")) {
            try AudioFileInfo.load(from: missing)
        }

        #expect(AudioFileError.unreadable("fake.mp3").errorDescription == "Couldn't open fake.mp3.")
        do {
            _ = try AudioFileInfo.load(from: fake)
            Issue.record("Loading a text file did not throw.")
        } catch {
            #expect(error.localizedDescription == "Couldn't open fake.mp3.")
        }
    }
}
