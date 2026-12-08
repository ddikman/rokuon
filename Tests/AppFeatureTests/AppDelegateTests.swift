import AppKit
import Foundation
import Testing

@testable import AppFeature

/// What the delegate says to the system when it is told to quit. The real answer, `reply(toApplicationShouldTerminate:)`,
/// would end the process that runs the tests, so the delegate is given one that writes it down.
private final class ReplyLog {
    private(set) var replies: [Bool] = []

    func record(_ reply: Bool) {
        replies.append(reply)
    }
}

/// The delegate is the one place files opened from Finder arrive, and the one place that can hold up a quit. It never
/// touches the real application: every test passes the shared one only because the methods ask for it.
@Suite(.timeLimit(.minutes(1)))
struct AppDelegateTests {
    // MARK: Files opened from Finder

    @Test func filesOpenedBeforeTheModelIsAttachedAreHeldAndPlayedOnceItIs() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a", "b", "c"])
        let delegate = AppDelegate()

        // On a cold launch Finder's files come before there is a window, so nothing can take them yet.
        delegate.application(NSApplication.shared, open: [files[0]])
        delegate.application(NSApplication.shared, open: [files[1], files[2]])
        await harness.model.waitForPendingWork()
        #expect(harness.library.tracks.isEmpty)

        delegate.attach(harness.model)
        await harness.model.waitForPendingWork()

        #expect(harness.library.tracks.map(\.displayName) == ["a.wav", "b.wav", "c.wav"])
        #expect(harness.model.nowPlayingID == harness.library.tracks.first?.id, "the first file opened plays")
        #expect(harness.player.status == .playing)
    }

    @Test func filesOpenedOnceTheModelIsAttachedGoStraightToIt() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a", "b"])
        let delegate = AppDelegate()
        delegate.attach(harness.model)

        delegate.application(NSApplication.shared, open: files)
        await harness.model.waitForPendingWork()

        #expect(harness.library.tracks.map(\.displayName) == ["a.wav", "b.wav"])
        #expect(harness.model.nowPlayingID == harness.library.tracks.first?.id)
    }

    @Test func attachingTwiceDoesNotOpenTheHeldFilesTwice() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a"])
        let delegate = AppDelegate()
        delegate.application(NSApplication.shared, open: files)

        delegate.attach(harness.model)
        await harness.model.waitForPendingWork()
        harness.model.player.stop()
        delegate.attach(harness.model)
        await harness.model.waitForPendingWork()

        #expect(harness.library.tracks.count == 1)
        #expect(harness.player.status == .idle, "the file is not played a second time")
    }

    @Test func openingNothingDoesNothing() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let delegate = AppDelegate()
        delegate.attach(harness.model)

        delegate.application(NSApplication.shared, open: [])
        await harness.model.waitForPendingWork()

        #expect(harness.library.tracks.isEmpty)
        #expect(harness.player.status == .idle)
    }

    // MARK: Quitting

    @Test func closingTheLastWindowQuits() {
        #expect(AppDelegate().applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared))
    }

    @Test func quittingWithoutAModelGoesAheadAtOnce() {
        let delegate = AppDelegate()
        let log = ReplyLog()
        delegate.replyToTermination = { log.record($0) }

        let answer = delegate.applicationShouldTerminate(NSApplication.shared)

        #expect(answer == .terminateNow)
        #expect(log.replies.isEmpty, "nothing was held up, so there is nothing to reply to")
    }

    @Test func quittingWaitsForTheModelAndRepliesOnce() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60))
        defer { harness.tearDown() }
        await harness.model.start()
        await harness.model.toggleRecording()
        let delegate = AppDelegate()
        let log = ReplyLog()
        delegate.replyToTermination = { log.record($0) }
        delegate.attach(harness.model)

        let answer = delegate.applicationShouldTerminate(NSApplication.shared)

        #expect(answer == .terminateLater)
        #expect(log.replies.isEmpty, "the system is answered when the recording is saved, not before")
        await delegate.terminationTask?.value
        #expect(log.replies == [true])
        #expect(harness.recorder.status == .idle)
        #expect(harness.persistence.saved.count == 1, "the recording was listed and the list written")
    }

    @Test func aSecondRequestToQuitWhileWaitingIsNotAnsweredTwice() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60))
        defer { harness.tearDown() }
        await harness.model.start()
        await harness.model.toggleRecording()
        let delegate = AppDelegate()
        let log = ReplyLog()
        delegate.replyToTermination = { log.record($0) }
        delegate.attach(harness.model)

        let first = delegate.applicationShouldTerminate(NSApplication.shared)
        let second = delegate.applicationShouldTerminate(NSApplication.shared)
        await delegate.terminationTask?.value

        #expect(first == .terminateLater)
        #expect(second == .terminateLater)
        #expect(log.replies == [true], "one reply, however many times the app was asked")
        #expect(harness.persistence.saveCount == 1, "and the model was prepared once")
    }

    @Test func filesOpenedWhileQuittingAreIgnored() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60))
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a"])
        let delegate = AppDelegate()
        delegate.replyToTermination = { _ in }
        delegate.attach(harness.model)

        _ = delegate.applicationShouldTerminate(NSApplication.shared)
        delegate.application(NSApplication.shared, open: files)
        await delegate.terminationTask?.value
        await harness.model.waitForPendingWork()

        #expect(harness.library.tracks.isEmpty, "a list changed while quitting would not be written")
        #expect(harness.player.status == .idle)
    }
}
