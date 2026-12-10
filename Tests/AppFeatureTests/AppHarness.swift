import ConverterFeature
import Foundation
import LibraryFeature
import PlayerFeature
import RecorderFeature
import RokuonCore
import RokuonTestSupport
import Testing

@testable import AppFeature

/// What the model handed to its `reveal` closure, in order.
final class RevealLog {
    private(set) var calls: [[URL]] = []

    func record(_ urls: [URL]) {
        calls.append(urls)
    }
}

/// An `AppModel` over a fake at every seam, with the engines and folders a test drives it through.
///
/// Library files are tone files in a temporary folder of the test's own, and recordings go to another. The recorder's
/// preferences, and the answers to the default app offers, live in a suite named by a path inside a third, so nothing
/// is written to `~/Library/Preferences`. The engines and the default app registry are fakes, so nothing here opens the
/// microphone, makes a sound or changes which app opens a format. `tearDown` removes the suite and the folders:
/// `defer { harness.tearDown() }`.
final class AppHarness {
    let files: TemporaryDirectory
    let recordings: TemporaryDirectory
    let preferences: TemporaryDirectory
    let persistence: InMemoryLibraryPersistence
    let playback = FakePlaybackEngine(duration: 10)
    let ticker = ManualTicker()
    let capture = FakeRecordingEngine()
    let conversion = FakeConversionEngine()
    let defaultApps = FakeDefaultAppRegistry()
    let revealed = RevealLog()
    let model: AppModel

    private let defaults: UserDefaults
    private let suiteName: String

    var library: LibraryStore { model.library }
    var player: PlayerModel { model.player }
    var recorder: RecorderModel { model.recorder }
    var converter: ConverterModel { model.converter }

    /// - Parameters:
    ///   - saveDelay: How long the list waits after a change before it writes.
    ///   - saved: The names of tone files the saved list already holds, as an earlier run would have left them.
    init(saveDelay: Duration = .milliseconds(10), saved: [String] = []) throws {
        files = try TemporaryDirectory()
        recordings = try TemporaryDirectory()
        preferences = try TemporaryDirectory()
        suiteName = preferences.url.appendingPathComponent("preferences").path
        defaults = try #require(UserDefaults(suiteName: suiteName))

        let filesFolder = files.url
        let savedTracks = try saved.map { name in
            let url = try ToneFile.make(duration: 1, named: name, in: filesFolder)
            return Track(url: url.resolvingSymlinksInPath(), duration: 1)
        }
        persistence = InMemoryLibraryPersistence(tracks: savedTracks)

        let recordingsFolder = recordings.url
        let recorder = RecorderModel(
            engine: capture,
            ticker: ManualTicker(),
            directory: { recordingsFolder },
            defaults: defaults,
        )
        let log = revealed
        model = AppModel(
            library: LibraryStore(persistence: persistence, saveDelay: saveDelay),
            player: PlayerModel(engine: playback, ticker: ticker, loadInfo: { _ in nil }),
            recorder: recorder,
            converter: ConverterModel(engine: conversion, fallbackDirectory: { recordingsFolder }),
            defaultAppOffers: DefaultAppOffers(registry: defaultApps, defaults: defaults),
            reveal: { log.record($0) },
        )
    }

    /// Writes a one-second tone file for each name (`a` is `a.wav`) and returns their URLs, without listing them.
    func makeFiles(_ names: [String]) throws -> [URL] {
        try names.map { try ToneFile.make(duration: 1, named: $0, in: files.url) }
    }

    /// Makes the files and puts them in the list, and returns the list's rows. The rows hold the URLs the list keeps,
    /// which are not always the ones the files were made at (`/var` is a link to `/private/var`).
    @discardableResult
    func addTracks(_ names: [String]) async throws -> [Track] {
        await library.add(try makeFiles(names))
        return library.tracks
    }

    func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        preferences.remove()
        recordings.remove()
        files.remove()
    }
}
