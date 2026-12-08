import AVFoundation
import Foundation
import RokuonTestSupport
import Testing

@testable import PlayerFeature

/// The live engine against real files in a temporary directory. Nothing here starts playback, so nothing is audible and
/// no audio device is touched: loading only reads the file, and the player's two delegate callbacks, which AVFoundation
/// makes when a file ends, are delivered by hand.
struct AVAudioPlayerEngineTests {
    private let engine = AVAudioPlayerEngine()

    // MARK: Loading

    @Test func loadReportsDuration() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let url = try ToneFile.make(.wav16, duration: 2, in: directory.url)

        try engine.load(url)

        #expect(abs(engine.duration - 2) < 0.1)
        #expect(engine.currentTime == 0)
        #expect(!engine.isPlaying)
    }

    /// Each fixture is one second long. Ogg Vorbis and Opus are tried only where this macOS can decode them.
    private func expectOneSecondLoad(of url: URL) throws {
        try engine.load(url)

        #expect(abs(engine.duration - 1) < 0.1, "\(url.lastPathComponent) should be one second long")
        #expect(!engine.isPlaying)
    }

    @Test func engineLoadsTheMP3Fixture() throws {
        try expectOneSecondLoad(of: Fixture.mp3)
    }

    @Test(.enabled(if: Fixture.canDecode(try Fixture.oggVorbis), "this macOS cannot decode Ogg Vorbis"))
    func engineLoadsTheOggVorbisFixture() throws {
        try expectOneSecondLoad(of: Fixture.oggVorbis)
    }

    @Test(.enabled(if: Fixture.canDecode(try Fixture.opus), "this macOS cannot decode Opus"))
    func engineLoadsTheOpusFixture() throws {
        try expectOneSecondLoad(of: Fixture.opus)
    }

    @Test func loadingGarbageThrows() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let url = directory.url.appendingPathComponent("fake.mp3")
        try "These are words, not music.".write(to: url, atomically: true, encoding: .utf8)

        #expect(throws: PlaybackError.unplayable("fake.mp3")) {
            try engine.load(url)
        }
    }

    @Test func aFailedLoadLeavesNothingLoaded() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        try engine.load(ToneFile.make(.wav16, duration: 2, in: directory.url))
        let url = directory.url.appendingPathComponent("fake.mp3")
        try "These are words, not music.".write(to: url, atomically: true, encoding: .utf8)

        #expect(throws: PlaybackError.self) {
            try engine.load(url)
        }

        #expect(engine.duration == 0)
        #expect(engine.currentTime == 0)
    }

    @Test func loadingAnotherFileReplacesTheFirst() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let short = try ToneFile.make(.wav16, duration: 1, named: "short", in: directory.url)
        let long = try ToneFile.make(.wav16, duration: 3, named: "long", in: directory.url)

        try engine.load(short)
        engine.seek(to: 0.5)
        try engine.load(long)

        #expect(abs(engine.duration - 3) < 0.1)
        #expect(engine.currentTime == 0)
    }

    /// The end-of-file tests below call the delegate by hand, so none of them would notice a player that was never given
    /// its delegate. This one looks at the player itself. The player holds its delegate unretained, so the engine holds
    /// it too, and the two must be the same object.
    @Test func loadWiresThePlayerDelegate() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }

        try engine.load(ToneFile.make(.wav16, duration: 1, in: directory.url))

        let delegate = try #require(engine.endDelegate)
        #expect(engine.player?.delegate === delegate)
    }

    // MARK: Seeking and unloading

    @Test func seekMovesCurrentTime() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        try engine.load(ToneFile.make(.wav16, duration: 2, in: directory.url))

        engine.seek(to: 1)
        #expect(abs(engine.currentTime - 1) < 0.05)

        engine.seek(to: 99)
        #expect(abs(engine.currentTime - engine.duration) < 0.05)
    }

    @Test(arguments: [-5.0, .nan, .infinity, -.infinity])
    func seekingToATimeBeforeTheStartOrNotANumberGoesToTheStart(time: TimeInterval) throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        try engine.load(ToneFile.make(.wav16, duration: 2, in: directory.url))
        engine.seek(to: 1)

        engine.seek(to: time)

        #expect(engine.currentTime == 0)
    }

    @Test func seekingWithNothingLoadedDoesNothing() {
        engine.seek(to: 1)

        #expect(engine.currentTime == 0)
        #expect(engine.duration == 0)
    }

    @Test func unloadResets() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        try engine.load(ToneFile.make(.wav16, duration: 2, in: directory.url))
        engine.seek(to: 1)

        engine.unload()

        #expect(engine.duration == 0)
        #expect(engine.currentTime == 0)
        #expect(!engine.isPlaying)
    }

    // MARK: The end of a file

    // AVFoundation tells the delegate that a file ended, from a queue of its own. These tests make those calls
    // themselves, because nothing here may start playback. What they cover is what the engine does with them: a clean
    // finish reaches `onFinish` and a file that cannot go on reaches `onFailure`, each on the main actor, one report
    // per run, and only for the file that is loaded.

    @Test(.timeLimit(.minutes(1)))
    func anEndReportedFromAnotherQueueReachesOnFinishOnTheMainThread() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        try engine.load(ToneFile.make(.wav16, duration: 1, in: directory.url))
        let delegate = try #require(engine.endDelegate)
        // AVAudioPlayer is not Sendable. The delegate never uses the player it is handed, so lending it to another
        // queue for this call is safe.
        nonisolated(unsafe) let player = try #require(engine.player)
        let queue = DispatchQueue.global()

        // The wait is a stream, not a continuation. When the time limit runs out it cancels the test, and only a wait
        // that notices the cancellation can end: a continuation that is never resumed would hang the suite instead of
        // failing it.
        let (finishes, announceFinish) = AsyncStream.makeStream(of: Bool.self)
        engine.onFinish = { announceFinish.yield(Thread.isMainThread) }
        queue.async {
            delegate.audioPlayerDidFinishPlaying(player, successfully: true)
        }

        var calls: [Bool] = []
        for await onTheMainThread in finishes {
            calls.append(onTheMainThread)
            break
        }

        #expect(calls == [true])
    }

    @Test func successfulFinishReportsFinish() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let reports = try loadAFileAndRecordReports(in: directory)
        let delegate = try #require(engine.endDelegate)
        let player = try #require(engine.player)

        delegate.audioPlayerDidFinishPlaying(player, successfully: true)
        await letQueuedWorkRun()

        #expect(reports.calls == [.finish])
    }

    @Test func failureReportsFailureOnce() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let reports = try loadAFileAndRecordReports(in: directory)
        let delegate = try #require(engine.endDelegate)
        let player = try #require(engine.player)

        delegate.audioPlayerDecodeErrorDidOccur(player, error: nil)
        delegate.audioPlayerDidFinishPlaying(player, successfully: false)
        await letQueuedWorkRun()

        #expect(reports.calls == [.failure])
    }

    /// A finish that says it did not succeed is the player giving up on the file, whether or not a decode error came
    /// first.
    @Test func anUnsuccessfulFinishAloneReportsFailure() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let reports = try loadAFileAndRecordReports(in: directory)
        let delegate = try #require(engine.endDelegate)
        let player = try #require(engine.player)

        delegate.audioPlayerDidFinishPlaying(player, successfully: false)
        await letQueuedWorkRun()

        #expect(reports.calls == [.failure])
    }

    @Test func aFinishThatSucceededAndAnotherForTheSameRunEndItOnce() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let reports = try loadAFileAndRecordReports(in: directory)
        let delegate = try #require(engine.endDelegate)
        let player = try #require(engine.player)

        delegate.audioPlayerDidFinishPlaying(player, successfully: true)
        delegate.audioPlayerDidFinishPlaying(player, successfully: true)
        await letQueuedWorkRun()

        #expect(reports.calls == [.finish])
    }

    @Test(arguments: Ending.allCases)
    func anEndFromAFileThatWasReplacedIsIgnored(ending: Ending) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let reports = try loadAFileAndRecordReports(in: directory)
        let replacedDelegate = try #require(engine.endDelegate)
        let replacedPlayer = try #require(engine.player)
        try engine.load(ToneFile.make(.wav16, duration: 1, named: "second", in: directory.url))

        ending.happens(to: replacedPlayer, reportedTo: replacedDelegate)
        await letQueuedWorkRun()
        #expect(reports.calls == [])

        // The file that is loaded now still counts.
        let delegate = try #require(engine.endDelegate)
        ending.happens(to: try #require(engine.player), reportedTo: delegate)
        await letQueuedWorkRun()
        #expect(reports.calls == [ending.report])
    }

    @Test(arguments: Ending.allCases)
    func anEndAfterUnloadIsIgnored(ending: Ending) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let reports = try loadAFileAndRecordReports(in: directory)
        let delegate = try #require(engine.endDelegate)
        let player = try #require(engine.player)

        engine.unload()
        ending.happens(to: player, reportedTo: delegate)
        await letQueuedWorkRun()

        #expect(reports.calls == [])
    }

    @Test(arguments: Ending.allCases)
    func anEndAlreadyOnItsWayWhenTheFileIsUnloadedIsIgnored(ending: Ending) async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let reports = try loadAFileAndRecordReports(in: directory)
        let delegate = try #require(engine.endDelegate)
        let player = try #require(engine.player)

        // The callback has been made, and its hop to the main actor is queued, when the file is unloaded.
        ending.happens(to: player, reportedTo: delegate)
        engine.unload()
        await letQueuedWorkRun()

        #expect(reports.calls == [])
    }

    // MARK: Helpers

    /// Loads a one second tone and records the calls to `onFinish` and `onFailure`.
    private func loadAFileAndRecordReports(in directory: TemporaryDirectory) throws -> Reports {
        try engine.load(ToneFile.make(.wav16, duration: 1, in: directory.url))
        let reports = Reports()
        engine.onFinish = { reports.calls.append(.finish) }
        engine.onFailure = { reports.calls.append(.failure) }
        return reports
    }

    /// Lets what is already queued for the main actor run: a job queued now runs after the ones before it.
    private func letQueuedWorkRun() async {
        await Task {}.value
    }
}

/// The two ways AVFoundation tells a delegate that a file has stopped: it finished cleanly, or it could not be decoded.
enum Ending: CaseIterable {
    case finished
    case couldNotBeDecoded

    /// The call the engine is expected to make for it.
    var report: Reports.Call {
        switch self {
        case .finished: .finish
        case .couldNotBeDecoded: .failure
        }
    }

    /// Makes the call AVFoundation makes on the delegate.
    func happens(to player: AVAudioPlayer, reportedTo delegate: PlaybackEndDelegate) {
        switch self {
        case .finished: delegate.audioPlayerDidFinishPlaying(player, successfully: true)
        case .couldNotBeDecoded: delegate.audioPlayerDecodeErrorDidOccur(player, error: nil)
        }
    }
}

/// What the engine reported, in order.
final class Reports {
    enum Call: Equatable {
        case finish
        case failure
    }

    var calls: [Call] = []
}
