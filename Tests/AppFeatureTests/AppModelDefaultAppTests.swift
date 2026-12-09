import AppKit
import Foundation
import RokuonTestSupport
import Testing

@testable import AppFeature

/// The offer to make Rokuon the default app for a format comes with the files Finder opens, and with nothing else.
/// Every model here sits over a fake registry, the harness's or the preview's own, so nothing in these tests reaches
/// macOS.
@Suite(.timeLimit(.minutes(1)))
struct AppModelDefaultAppTests {
    // MARK: Files Finder opens

    @Test func aFileFinderOpensBringsTheOfferForItsFormat() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a"])
        let delegate = AppDelegate()
        delegate.attach(harness.model)

        delegate.application(NSApplication.shared, open: files)
        await harness.model.waitForPendingWork()

        #expect(harness.model.defaultAppOffers.current?.formatName == "WAV")
        #expect(harness.player.status == .playing, "the offer never holds the file back")
    }

    @Test func filesFinderOpensBeforeTheWindowBringTheirOfferOnceItAppears() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a"])
        let delegate = AppDelegate()

        delegate.application(NSApplication.shared, open: files)
        await harness.model.waitForPendingWork()
        #expect(harness.model.defaultAppOffers.current == nil, "the files wait for the model, and so does their offer")

        delegate.attach(harness.model)
        await harness.model.waitForPendingWork()

        #expect(harness.model.defaultAppOffers.current?.formatName == "WAV")
        #expect(harness.player.status == .playing)
    }

    @Test func filesOfSeveralFormatsBringAnOfferEachInTheOrderTheyOpened() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        // b.wav opens before a.flac, so the order the files open in and the order of their names disagree.
        let wav = try harness.makeFiles(["b"])
        let flac = try ToneFile.make(.flac16, duration: 1, named: "a", in: harness.files.url)
        let delegate = AppDelegate()
        delegate.attach(harness.model)

        delegate.application(NSApplication.shared, open: wav + [flac])
        await harness.model.waitForPendingWork()

        #expect(harness.model.defaultAppOffers.waiting.map(\.formatName) == ["WAV", "FLAC"])
    }

    @Test func aListedFileFinderOpensStillBringsTheOffer() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let tracks = try await harness.addTracks(["a"])
        #expect(harness.model.defaultAppOffers.current == nil, "a file added from inside the app asks nothing")
        let delegate = AppDelegate()
        delegate.attach(harness.model)
        // The file as Finder names it, not as the list keeps it.
        let again = harness.files.url.appendingPathComponent("a.wav")

        delegate.application(NSApplication.shared, open: [again])
        await harness.model.waitForPendingWork()

        #expect(harness.library.tracks.map(\.id) == tracks.map(\.id), "no second row for the same file")
        #expect(harness.model.defaultAppOffers.current?.formatName == "WAV")
    }

    @Test func aFileThatCannotBeOpenedBringsNoOffer() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let notAudio = harness.files.url.appendingPathComponent("bad.wav")
        try Data("This is a text file, not audio.\n".utf8).write(to: notAudio)
        let delegate = AppDelegate()
        delegate.attach(harness.model)

        delegate.application(NSApplication.shared, open: [notAudio])
        await harness.model.waitForPendingWork()

        #expect(harness.library.tracks.isEmpty)
        #expect(harness.model.defaultAppOffers.current == nil)
    }

    // MARK: Files that do not come from Finder

    @Test func filesAddedInTheWindowBringNoOffer() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let wav = try harness.makeFiles(["a"])
        let flac = try ToneFile.make(.flac16, duration: 1, named: "b", in: harness.files.url)

        harness.model.openInBackground(wav, playFirst: false)
        await harness.model.waitForPendingWork()
        await harness.model.open([flac], playFirst: false)

        #expect(harness.library.tracks.map(\.displayName) == ["a.wav", "b.flac"], "both files were added")
        #expect(harness.model.defaultAppOffers.current == nil)
    }

    // MARK: Quitting

    @Test func filesFinderOpensOnceQuittingBeganAreIgnored() async throws {
        let harness = try AppHarness(saveDelay: .seconds(60))
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a"])
        await harness.model.prepareForTermination()

        harness.model.openFromFinder(files)
        await harness.model.waitForPendingWork()

        #expect(harness.library.tracks.isEmpty, "a list changed while quitting would not be written")
        #expect(harness.player.status == .idle)
        #expect(harness.model.defaultAppOffers.current == nil)
    }

    /// From macOS 26.4, changing the default app can wait on macOS's own confirmation for as long as the person leaves
    /// it, which may be for ever. Quitting could never finish that request, so it must not wait for it: a quit that did
    /// would hang whenever a confirmation went unanswered.
    @Test func quittingNeverWaitsForAnUnansweredConfirmation() async throws {
        let harness = try AppHarness()
        defer { harness.tearDown() }
        let files = try harness.makeFiles(["a"])
        let delegate = AppDelegate()
        delegate.attach(harness.model)
        delegate.application(NSApplication.shared, open: files)
        await harness.model.waitForPendingWork()
        let offer = try #require(harness.model.defaultAppOffers.current)
        harness.defaultApps.heldTypes = [offer.id]
        harness.model.defaultAppOffers.switchDefault()
        await harness.defaultApps.waitForRequests(1)

        await harness.model.prepareForTermination()

        #expect(harness.defaultApps.defaultTypes.isEmpty, "the confirmation is still waiting for the person")
        harness.defaultApps.answerHeld()
    }

    // MARK: The window in review

    @Test func theOfferPreviewShowsTheOfferForThePlayingFormat() {
        let model = AppModel.preview(.defaultAppOffer)

        #expect(model.defaultAppOffers.current?.formatName == "MP3")
        #expect(model.nowPlayingID != nil)
        let playing = model.library.tracks.first { $0.id == model.nowPlayingID }
        #expect(playing?.url.pathExtension.lowercased() == "mp3", "the offer is for the format of the playing row")
    }
}
