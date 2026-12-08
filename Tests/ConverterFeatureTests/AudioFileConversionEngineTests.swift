import AVFoundation
import ConverterFeature
import Foundation
import RokuonCore
import RokuonTestSupport
import Testing
import os

/// A flag that a `@Sendable` closure can set and a test can read afterwards.
private nonisolated final class Flag: Sendable {
    private let state = OSAllocatedUnfairLock(initialState: false)

    func raise() { state.withLock { $0 = true } }
    var isRaised: Bool { state.withLock { $0 } }
}

private struct NoBuffer: Error {}

struct AudioFileConversionEngineTests {
    // MARK: Helpers

    /// Converts `source` to `format` as `<name>.<extension>` in `directory` and returns the output's URL.
    @discardableResult
    private func convert(
        _ source: URL,
        to format: ConversionFormat,
        named name: String = "out",
        in directory: URL,
        log: ProgressLog = ProgressLog(),
    ) async throws -> URL {
        let destination = directory.appendingPathComponent("\(name).\(format.fileExtension)")
        try await AudioFileConversionEngine()
            .convert(
                source,
                to: format,
                destination: destination,
                progress: { log.record($0) },
            )
        return destination
    }

    /// The name `AudioFileInfo` gives a file written in `format`.
    private static func formatName(of format: ConversionFormat) -> String {
        switch format {
        case .wav: "WAV"
        case .aiff: "AIFF"
        case .m4aAAC: "AAC"
        case .appleLossless: "Apple Lossless"
        case .flac: "FLAC"
        }
    }

    /// Every sample of a file as 32-bit integers, one array per channel. Reading a 16 or 24-bit file this way is exact,
    /// so two files can be compared sample by sample.
    private func samples(of url: URL) throws -> [[Int32]] {
        let chunkFrames: AVAudioFrameCount = 16_384
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatInt32, interleaved: false)
        let channelCount = Int(file.processingFormat.channelCount)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: chunkFrames) else {
            throw NoBuffer()
        }

        var result = [[Int32]](repeating: [], count: channelCount)
        while file.framePosition < file.length {
            let count = AVAudioFrameCount(min(Int64(chunkFrames), file.length - file.framePosition))
            try file.read(into: buffer, frameCount: count)
            guard let channels = buffer.int32ChannelData else { throw NoBuffer() }
            for channel in 0..<channelCount {
                result[channel].append(contentsOf: UnsafeBufferPointer(start: channels[channel], count: Int(count)))
            }
        }
        return result
    }

    /// `nil` when the two files hold exactly the same samples, otherwise a short account of the first difference. A
    /// test compares this with `nil` instead of the arrays, so a failure does not print tens of thousands of numbers.
    private func firstDifference(between first: URL, and second: URL) throws -> String? {
        let before = try samples(of: first)
        let after = try samples(of: second)
        guard before.count == after.count else {
            return "\(before.count) channels against \(after.count)"
        }
        for channel in before.indices {
            guard before[channel].count == after[channel].count else {
                return "channel \(channel + 1) has \(before[channel].count) frames against \(after[channel].count)"
            }
            if let frame = before[channel].indices.first(where: { before[channel][$0] != after[channel][$0] }) {
                return
                    "channel \(channel + 1), frame \(frame): \(before[channel][frame]) against \(after[channel][frame])"
            }
        }
        return nil
    }

    /// A 16-bit WAV, a half-second long unless `frames` says otherwise, in which channel `n` holds the constant
    /// `n * 1000`, so a channel that moves can be seen. With a `layoutTag` the channels are labelled as that layout, for
    /// example 5.1. Made without computing a tone, so a long source costs next to nothing.
    private func makeChannelCodedSource(
        channels: Int,
        frames: AVAudioFrameCount = 22_050,
        layoutTag: AudioChannelLayoutTag? = nil,
        in directory: URL,
    ) throws -> URL {
        let url = directory.appendingPathComponent("coded.wav")
        var settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        if let layoutTag, let layout = AVAudioChannelLayout(layoutTag: layoutTag) {
            settings[AVChannelLayoutKey] = Data(bytes: layout.layout, count: MemoryLayout<AudioChannelLayout>.size)
        }

        let file = try AVAudioFile(
            forWriting: url,
            settings: settings,
            commonFormat: .pcmFormatInt16,
            interleaved: false,
        )
        guard
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames),
            let data = buffer.int16ChannelData
        else {
            throw NoBuffer()
        }
        buffer.frameLength = frames
        for channel in 0..<channels {
            for frame in 0..<Int(frames) {
                data[channel][frame] = Int16((channel + 1) * 1000)
            }
        }
        try file.write(from: buffer)
        file.close()
        return url
    }

    private func layoutTag(of url: URL) throws -> AudioChannelLayoutTag? {
        try AVAudioFile(forReading: url).processingFormat.channelLayout?.layoutTag
    }

    // MARK: Formats

    @Test(arguments: ConversionFormat.allCases)
    func convertsToEveryFormat(format: ConversionFormat) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, in: directory.url)

        let output = try await convert(source, to: format, in: directory.url)

        #expect(FileManager.default.fileExists(atPath: output.path))
        let info = try AudioFileInfo.load(from: output)
        #expect(info.formatName == Self.formatName(of: format))
        #expect(info.sampleRate == 44_100)
        #expect(info.channelCount == 1)
        #expect(abs(info.duration - 1.0) < 0.1)
        #expect(info.bitDepth == (format == .m4aAAC ? nil : 16))
    }

    @Test func convertsFromAnMP3Fixture() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }

        let mp3 = try await convert(Fixture.mp3, to: .wav, named: "mp3", in: directory.url)

        let mp3Info = try AudioFileInfo.load(from: mp3)
        #expect(abs(mp3Info.duration - 1.0) < 0.15)
        #expect(mp3Info.sampleRate == 44_100)
        #expect(mp3Info.channelCount == 1)
        #expect(mp3Info.bitDepth == 16)
    }

    @Test(.enabled(if: Fixture.canDecode(try Fixture.oggVorbis), "this macOS cannot decode Ogg Vorbis"))
    func convertsFromAnOggVorbisFixture() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }

        let ogg = try await convert(Fixture.oggVorbis, to: .wav, named: "ogg", in: directory.url)

        let oggInfo = try AudioFileInfo.load(from: ogg)
        #expect(abs(oggInfo.duration - 1.0) < 0.15)
        #expect(oggInfo.sampleRate == 44_100)
        #expect(oggInfo.channelCount == 2)
    }

    @Test(.enabled(if: Fixture.canDecode(try Fixture.opus), "this macOS cannot decode Opus"))
    func convertsFromAnOpusFixture() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }

        let opus = try await convert(Fixture.opus, to: .wav, named: "opus", in: directory.url)

        let opusInfo = try AudioFileInfo.load(from: opus)
        #expect(abs(opusInfo.duration - 1.0) < 0.15)
        #expect(opusInfo.sampleRate == 48_000)
    }

    @Test(arguments: ConversionFormat.allCases)
    func stereoIsPreserved(format: ConversionFormat) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, duration: 0.5, channels: 2, in: directory.url)

        let output = try await convert(source, to: format, in: directory.url)

        let info = try AudioFileInfo.load(from: output)
        #expect(info.channelCount == 2)
        #expect(info.sampleRate == 44_100)
        #expect(abs(info.duration - 0.5) < 0.1)
    }

    /// What the depth of a converted file is for each kind of source: 24 only when the source is lossless with more
    /// than 16 bits.
    @Test(
        arguments: [
            (ToneFile.Kind.wav16, 16),
            (.wav24, 24),
            (.aiff16, 16),
            (.m4aAAC, 16),
            (.appleLossless16, 16),
            (.appleLossless24, 24),
            (.flac16, 16),
            (.flac24, 24),
        ]
    )
    func everySourceKindIsReadAndGetsTheRightDepth(kind: ToneFile.Kind, expectedDepth: Int) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(kind, in: directory.url)

        let output = try await convert(source, to: .wav, in: directory.url)

        let info = try AudioFileInfo.load(from: output)
        #expect(info.bitDepth == expectedDepth)
        #expect(info.sampleRate == 44_100)
        #expect(info.channelCount == 1)
        #expect(abs(info.duration - 1.0) < 0.1)
    }

    @Test func highResLosslessKeeps24Bit() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav24, sampleRate: 96_000, channels: 2, in: directory.url)

        let flac = try await convert(source, to: .flac, in: directory.url)
        let aac = try await convert(source, to: .m4aAAC, in: directory.url)

        let flacInfo = try AudioFileInfo.load(from: flac)
        #expect(flacInfo.bitDepth == 24)
        #expect(flacInfo.sampleRate == 96_000)
        #expect(flacInfo.channelCount == 2)

        // AAC tops out at 48 kHz: the audio is resampled, not just labelled differently, so it lasts as long as before.
        let aacInfo = try AudioFileInfo.load(from: aac)
        #expect(aacInfo.sampleRate == 48_000)
        #expect(aacInfo.channelCount == 2)
        #expect(abs(aacInfo.duration - 1.0) < 0.1)
    }

    /// The lossless formats keep every sample: converting 16 bits to 16 and 24 bits to 24 changes nothing. For 24 bits
    /// this is also the proof that FLAC and Apple Lossless really are written at 24 bits.
    @Test(
        arguments: [ToneFile.Kind.wav16, .wav24],
        [ConversionFormat.wav, .aiff, .appleLossless, .flac],
    )
    func losslessFormatsKeepEverySample(kind: ToneFile.Kind, format: ConversionFormat) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(kind, duration: 0.5, sampleRate: 48_000, channels: 2, in: directory.url)

        let output = try await convert(source, to: format, in: directory.url)

        let expectedDepth = kind == .wav24 ? 24 : 16
        #expect(try AudioFileInfo.load(from: output).bitDepth == expectedDepth)
        #expect(try samples(of: output)[1].count == 24_000)
        #expect(try firstDifference(between: source, and: output) == nil)
    }

    // MARK: Sample rates and channels the encoders are picky about

    /// The plan asks for 128 kbps mono and 256 kbps stereo, which the AAC encoder only accepts from 44.1 kHz up.
    @Test(
        arguments: [
            (8_000.0, 1),
            (8_000.0, 2),
            (11_025.0, 1),
            (22_050.0, 1),
            (22_050.0, 2),
            (32_000.0, 1),
            (32_000.0, 2),
        ]
    )
    func lowSampleRatesConvertToAAC(sampleRate: Double, channels: Int) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(
            .wav16,
            duration: 0.5,
            sampleRate: sampleRate,
            channels: channels,
            in: directory.url,
        )

        let output = try await convert(source, to: .m4aAAC, in: directory.url)

        let info = try AudioFileInfo.load(from: output)
        #expect(info.formatName == "AAC")
        #expect(info.sampleRate == sampleRate)
        #expect(info.channelCount == channels)
        #expect(abs(info.duration - 0.5) < 0.1)
    }

    /// AAC only has a handful of sample rates. Any other rate is resampled to the next one up, so nothing is lost and the
    /// audio lasts as long as it did.
    @Test(
        arguments: [
            (44_056.0, 44_100.0),
            (37_800.0, 44_100.0),
            (29_400.0, 32_000.0),
            (9_600.0, 11_025.0),
        ]
    )
    func oddSampleRatesConvertToAAC(sampleRate: Double, expectedRate: Double) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, duration: 0.5, sampleRate: sampleRate, in: directory.url)

        let output = try await convert(source, to: .m4aAAC, in: directory.url)

        let info = try AudioFileInfo.load(from: output)
        #expect(info.sampleRate == expectedRate)
        #expect(abs(info.duration - 0.5) < 0.1)
    }

    /// Only WAV and AIFF are written with more than two channels. The others are refused before anything is created,
    /// because they cannot take the source's channel layout without mislabelling or losing channels.
    @Test(arguments: ConversionFormat.allCases)
    func sixChannelSourceNeverCrashes(format: ConversionFormat) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, duration: 0.5, channels: 6, named: "surround", in: directory.url)
        let destination = directory.url.appendingPathComponent("out.\(format.fileExtension)")

        do {
            try await AudioFileConversionEngine()
                .convert(source, to: format, destination: destination, progress: { _ in })
        } catch {
            #expect(error as? ConversionError == .unsupportedLayout("surround.wav"))
            #expect(!FileManager.default.fileExists(atPath: destination.path))
            #expect(![ConversionFormat.wav, .aiff].contains(format))
            return
        }

        #expect([ConversionFormat.wav, .aiff].contains(format))
        let info = try AudioFileInfo.load(from: destination)
        #expect(info.channelCount == 6)
        #expect(info.sampleRate == 44_100)
        #expect(abs(info.duration - 0.5) < 0.1)
    }

    /// The channels of a six-channel file stay where they were.
    @Test(arguments: [ConversionFormat.wav, .aiff])
    func sixChannelsKeepTheirOrder(format: ConversionFormat) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeChannelCodedSource(channels: 6, in: directory.url)

        let output = try await convert(source, to: format, in: directory.url)

        #expect(try firstDifference(between: source, and: output) == nil)
    }

    /// A 5.1 file stays a 5.1 file: the layout that labels the channels is written to the new file as well.
    @Test(arguments: [ConversionFormat.wav, .aiff])
    func aSurroundLayoutIsKept(format: ConversionFormat) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeChannelCodedSource(
            channels: 6,
            layoutTag: kAudioChannelLayoutTag_MPEG_5_1_A,
            in: directory.url,
        )

        let output = try await convert(source, to: format, in: directory.url)

        #expect(try layoutTag(of: source) == kAudioChannelLayoutTag_MPEG_5_1_A)
        #expect(try layoutTag(of: output) == kAudioChannelLayoutTag_MPEG_5_1_A)
        #expect(try firstDifference(between: source, and: output) == nil)
    }

    // MARK: Chunks

    /// The engine reads and writes 32 768 frames at a time. 70 001 frames are two full chunks and a bit, so the joins
    /// between chunks and the last, partial chunk are both in play: not a frame may be lost, repeated or moved.
    @Test(arguments: [ConversionFormat.wav, .aiff, .appleLossless, .flac])
    func chunkJoinsAreExact(format: ConversionFormat) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, duration: 70_001.0 / 44_100, channels: 2, in: directory.url)

        let output = try await convert(source, to: format, in: directory.url)

        #expect(try samples(of: output)[0].count == 70_001)
        #expect(try firstDifference(between: source, and: output) == nil)
    }

    /// The same for a source that is resampled on the way: 96 kHz is more than AAC takes, so it comes out at 48 kHz.
    /// The new file lasts as long as the source, to a hundredth of a second, so no chunk was dropped or cut short and
    /// the converter's tail was written.
    @Test func chunkJoinsAreExactWhenTheSourceIsResampled() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, duration: 2, sampleRate: 96_000, in: directory.url)

        let output = try await convert(source, to: .m4aAAC, in: directory.url)

        let info = try AudioFileInfo.load(from: output)
        #expect(info.sampleRate == 48_000)
        #expect(abs(info.duration - 2.0) < 0.01)
    }

    // MARK: Progress

    @Test func reportsProgressInSteps() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, duration: 30, in: directory.url)
        let log = ProgressLog()

        try await convert(source, to: .wav, in: directory.url, log: log)

        let values = log.values
        #expect(values.count >= 3)
        #expect(values == values.sorted())
        #expect(values.allSatisfy { $0 >= 0 && $0 <= 1 })
        #expect(values.last == 1.0)
        #expect(values.dropLast().allSatisfy { $0 < 1 })
    }

    /// A long file is not reported after every chunk: each report is a job for the main actor, and a two-hour file has
    /// thousands of chunks. There is one report per whole percent at most, they never go down, and the last is exactly 1.
    /// 3 500 000 frames are 107 chunks, so a report for every one of them would be more than there are percent.
    @Test func progressIsReportedAtMostOncePerPercent() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeChannelCodedSource(channels: 1, frames: 3_500_000, in: directory.url)
        let log = ProgressLog()

        try await convert(source, to: .wav, in: directory.url, log: log)

        let values = log.values
        #expect(values.count <= 101)
        #expect(values == values.sorted())
        #expect(values.last == 1.0)
        let percents = values.dropLast().map { Int($0 * 100) }
        #expect(Set(percents).count == percents.count, "Two reports fell in the same whole percent.")
    }

    /// A source with no audio in it has nothing to divide by. When the new file opens, which it does with nothing in it,
    /// the call ends at exactly 1. When the writer leaves nothing that opens (Apple's FLAC writer does), the call fails
    /// as `.conversionFailed`, never reports 1, and leaves nothing behind.
    @Test(arguments: ConversionFormat.allCases)
    func aSourceWithoutFramesEndsAtOne(format: ConversionFormat) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, duration: 0, in: directory.url)
        let destination = directory.url.appendingPathComponent("out.\(format.fileExtension)")
        let log = ProgressLog()

        do {
            try await AudioFileConversionEngine()
                .convert(source, to: format, destination: destination, progress: { log.record($0) })
        } catch {
            #expect(error as? ConversionError == .conversionFailed("tone.wav"))
            #expect(log.values.isEmpty)
            #expect(!FileManager.default.fileExists(atPath: destination.path))
            return
        }

        #expect(log.values == [1.0])
        #expect(try AVAudioFile(forReading: destination).length == 0)
    }

    /// Apple's FLAC writer leaves a header and no audio for a source of about 4 600 frames or fewer, and reports no
    /// error. Which formats do that, and from how many frames on, is up to the platform, so the rule is what the person
    /// is left holding: either the call fails and nothing is left at the destination, or the output opens and has audio.
    @Test(arguments: ConversionFormat.allCases, [1, 100, 4_500, 5_000, 70_001])
    func shortSourcesNeverLeaveAnUnreadableFile(format: ConversionFormat, frames: Int) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, duration: Double(frames) / 44_100, in: directory.url)
        let destination = directory.url.appendingPathComponent("out.\(format.fileExtension)")
        let log = ProgressLog()

        do {
            try await AudioFileConversionEngine()
                .convert(source, to: format, destination: destination, progress: { log.record($0) })
        } catch {
            #expect(error as? ConversionError == .conversionFailed("tone.wav"))
            #expect(!FileManager.default.fileExists(atPath: destination.path))
            #expect(!log.values.contains(1))
            return
        }

        #expect(log.values.last == 1.0)
        let output = try AVAudioFile(forReading: destination)
        #expect(output.length > 0)
    }

    /// The model calls the engine from the main actor. A two-hour file must not hold the main thread, so the work, and
    /// with it every progress call, happens somewhere else.
    @Test func runsOffTheMainThread() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, duration: 5, in: directory.url)
        let log = ProgressLog()

        try await convert(source, to: .wav, in: directory.url, log: log)

        #expect(!log.values.isEmpty)
        #expect(log.callsOnTheMainThread == 0)
    }

    // MARK: Cancelling, failing, never overwriting

    @Test func cancellationRemovesPartialOutput() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, duration: 120, in: directory.url)
        let destination = directory.url.appendingPathComponent("out.wav")
        let existedWhileConverting = Flag()

        let conversion = Task {
            try await AudioFileConversionEngine()
                .convert(
                    source,
                    to: .wav,
                    destination: destination,
                    progress: { _ in
                        // A report comes after a chunk has been written, so the output is there by now.
                        if FileManager.default.fileExists(atPath: destination.path) {
                            existedWhileConverting.raise()
                        }
                        withUnsafeCurrentTask { $0?.cancel() }
                    },
                )
        }

        await #expect(throws: CancellationError.self) {
            try await conversion.value
        }
        #expect(existedWhileConverting.isRaised)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    @Test func aCancelledCallDoesNotEvenClaimTheDestination() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, in: directory.url)
        let destination = directory.url.appendingPathComponent("out.wav")

        // The task runs on the main actor, which is busy until the test awaits, so it is cancelled before it starts.
        let conversion = Task {
            try await AudioFileConversionEngine()
                .convert(source, to: .wav, destination: destination, progress: { _ in })
        }
        conversion.cancel()

        await #expect(throws: CancellationError.self) {
            try await conversion.value
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test func failureRemovesPartialOutput() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let fake = directory.url.appendingPathComponent("fake.mp3")
        try Data("This is a text file, not audio.\n".utf8).write(to: fake)
        let destination = directory.url.appendingPathComponent("out.wav")

        await #expect(throws: ConversionError.unreadableSource("fake.mp3")) {
            try await AudioFileConversionEngine().convert(fake, to: .wav, destination: destination, progress: { _ in })
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        #expect(try Data(contentsOf: fake) == Data("This is a text file, not audio.\n".utf8))
    }

    /// A file that stops short of the length it declares opens, reads for a while, and then throws. That is a source
    /// that cannot be read, however much of it came through: the call fails as one, and what had been written of the
    /// new file is removed. The first chunk reads fine here, so the output exists when the second one breaks.
    @Test func aCutOffSourceFailsAndLeavesNothing() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let whole = try Data(contentsOf: Fixture.mp3)
        let cutOff = directory.url.appendingPathComponent("cut.mp3")
        try whole.prefix(whole.count * 9 / 10).write(to: cutOff)
        let destination = directory.url.appendingPathComponent("out.wav")
        let log = ProgressLog()

        await #expect(throws: ConversionError.unreadableSource("cut.mp3")) {
            try await AudioFileConversionEngine()
                .convert(cutOff, to: .wav, destination: destination, progress: { log.record($0) })
        }
        #expect(!log.values.isEmpty, "The source should have broken after its first chunk was written.")
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    /// A failure after the name has been claimed removes the claimed file again. AAC cannot be put in a WAV file, so
    /// Core Audio refuses to create the output only after the engine has claimed the name.
    @Test func aFailureAfterClaimingTheNameRemovesTheClaimedFile() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, in: directory.url)
        let destination = directory.url.appendingPathComponent("out.wav")

        await #expect(throws: ConversionError.writeFailed("out.wav")) {
            try await AudioFileConversionEngine()
                .convert(
                    source,
                    to: .m4aAAC,
                    destination: destination,
                    progress: { _ in },
                )
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test func aMissingSourceIsReportedByName() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let missing = directory.url.appendingPathComponent("gone.flac")
        let destination = directory.url.appendingPathComponent("out.wav")

        await #expect(throws: ConversionError.unreadableSource("gone.flac")) {
            try await AudioFileConversionEngine()
                .convert(missing, to: .wav, destination: destination, progress: { _ in })
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test func neverOverwrites() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, in: directory.url)
        let destination = directory.url.appendingPathComponent("out.wav")
        let precious = Data("somebody's own file".utf8)
        try precious.write(to: destination)

        await #expect(throws: ConversionError.writeFailed("out.wav")) {
            try await AudioFileConversionEngine()
                .convert(source, to: .wav, destination: destination, progress: { _ in })
        }
        #expect(try Data(contentsOf: destination) == precious)
    }

    /// Asked to write a file over its own source, the engine refuses and the source is as it was.
    @Test func neverOverwritesTheSource() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, in: directory.url)
        let before = try Data(contentsOf: source)

        await #expect(throws: ConversionError.writeFailed("tone.wav")) {
            try await AudioFileConversionEngine().convert(source, to: .wav, destination: source, progress: { _ in })
        }
        #expect(try Data(contentsOf: source) == before)
    }

    @Test func aDestinationInAMissingFolderIsAWriteFailure() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, in: directory.url)
        let destination = directory.url.appendingPathComponent("nowhere/out.wav")

        await #expect(throws: ConversionError.writeFailed("out.wav")) {
            try await AudioFileConversionEngine()
                .convert(source, to: .wav, destination: destination, progress: { _ in })
        }
        #expect(!FileManager.default.fileExists(atPath: destination.deletingLastPathComponent().path))
    }

    /// A destination that is a link is a name that is taken: nothing is written through it, so the file it points to
    /// keeps what it holds and the link is still there.
    @Test func neverWritesThroughALink() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, in: directory.url)
        let target = directory.url.appendingPathComponent("target.wav")
        let precious = Data("somebody's own file".utf8)
        try precious.write(to: target)
        let link = directory.url.appendingPathComponent("link.wav")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        await #expect(throws: ConversionError.writeFailed("link.wav")) {
            try await AudioFileConversionEngine().convert(source, to: .wav, destination: link, progress: { _ in })
        }
        #expect(try Data(contentsOf: target) == precious)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == target.path)
    }

    /// A link that points nowhere is a name that is taken as well: the file it names is not created.
    @Test func neverCreatesTheFileADanglingLinkNames() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try ToneFile.make(.wav16, in: directory.url)
        let target = directory.url.appendingPathComponent("target.wav")
        let link = directory.url.appendingPathComponent("link.wav")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        await #expect(throws: ConversionError.writeFailed("link.wav")) {
            try await AudioFileConversionEngine().convert(source, to: .wav, destination: link, progress: { _ in })
        }
        #expect(!FileManager.default.fileExists(atPath: target.path))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == target.path)
    }
}
