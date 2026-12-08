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

    @Test func loadsEveryFixture() throws {
        for url in [try Fixture.mp3, try Fixture.oggVorbis, try Fixture.opus] {
            try engine.load(url)

            #expect(abs(engine.duration - 1) < 0.1, "\(url.lastPathComponent) should be one second long")
            #expect(!engine.isPlaying)
        }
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
    // themselves, because nothing here may start playback. What they cover is what the engine does with them: they
    // reach `onFinish` on the main actor, once per run, and only for the file that is loaded.

    @Test func anEndReportedFromAnotherQueueReachesOnFinishOnTheMainThread() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        try engine.load(ToneFile.make(.wav16, duration: 1, in: directory.url))
        let delegate = try #require(engine.endDelegate)
        // AVAudioPlayer is not Sendable. The delegate never uses the player it is handed, so lending it to another
        // queue for this call is safe.
        nonisolated(unsafe) let player = try #require(engine.player)
        let queue = DispatchQueue.global()

        var calls: [Bool] = []
        await withCheckedContinuation { continuation in
            engine.onFinish = {
                calls.append(Thread.isMainThread)
                continuation.resume()
            }
            queue.async {
                delegate.audioPlayerDidFinishPlaying(player, successfully: true)
            }
        }

        #expect(calls == [true])
    }

    @Test func aDecodeErrorFollowedByAFailedFinishEndsTheRunOnce() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let counter = try loadAFileAndCountFinishes(in: directory)
        let delegate = try #require(engine.endDelegate)
        let player = try #require(engine.player)

        delegate.audioPlayerDecodeErrorDidOccur(player, error: nil)
        delegate.audioPlayerDidFinishPlaying(player, successfully: false)
        await letQueuedWorkRun()

        #expect(counter.finishes == 1)
    }

    @Test func aFinishThatSucceededAndANotherForTheSameRunEndItOnce() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let counter = try loadAFileAndCountFinishes(in: directory)
        let delegate = try #require(engine.endDelegate)
        let player = try #require(engine.player)

        delegate.audioPlayerDidFinishPlaying(player, successfully: true)
        delegate.audioPlayerDidFinishPlaying(player, successfully: true)
        await letQueuedWorkRun()

        #expect(counter.finishes == 1)
    }

    @Test func anEndFromAFileThatWasReplacedIsIgnored() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let counter = try loadAFileAndCountFinishes(in: directory)
        let replacedDelegate = try #require(engine.endDelegate)
        let replacedPlayer = try #require(engine.player)
        try engine.load(ToneFile.make(.wav16, duration: 1, named: "second", in: directory.url))

        replacedDelegate.audioPlayerDidFinishPlaying(replacedPlayer, successfully: true)
        await letQueuedWorkRun()
        #expect(counter.finishes == 0)

        // The file that is loaded now still counts.
        let delegate = try #require(engine.endDelegate)
        delegate.audioPlayerDidFinishPlaying(try #require(engine.player), successfully: true)
        await letQueuedWorkRun()
        #expect(counter.finishes == 1)
    }

    @Test func anEndAfterUnloadIsIgnored() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let counter = try loadAFileAndCountFinishes(in: directory)
        let delegate = try #require(engine.endDelegate)
        let player = try #require(engine.player)

        engine.unload()
        delegate.audioPlayerDidFinishPlaying(player, successfully: true)
        await letQueuedWorkRun()

        #expect(counter.finishes == 0)
    }

    @Test func anEndAlreadyOnItsWayWhenTheFileIsUnloadedIsIgnored() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let counter = try loadAFileAndCountFinishes(in: directory)
        let delegate = try #require(engine.endDelegate)
        let player = try #require(engine.player)

        // The callback has been made, and its hop to the main actor is queued, when the file is unloaded.
        delegate.audioPlayerDidFinishPlaying(player, successfully: true)
        engine.unload()
        await letQueuedWorkRun()

        #expect(counter.finishes == 0)
    }

    // MARK: Helpers

    /// Loads a one second tone and counts the times `onFinish` is called.
    private func loadAFileAndCountFinishes(in directory: TemporaryDirectory) throws -> FinishCounter {
        try engine.load(ToneFile.make(.wav16, duration: 1, in: directory.url))
        let counter = FinishCounter()
        engine.onFinish = { counter.finishes += 1 }
        return counter
    }

    /// Lets what is already queued for the main actor run: a job queued now runs after the ones before it.
    private func letQueuedWorkRun() async {
        await Task {}.value
    }
}

private final class FinishCounter {
    var finishes = 0
}
