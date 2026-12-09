import ConverterFeature
import Foundation
import LibraryFeature
import Observation
import PlayerFeature
import RecorderFeature
import RokuonCore
import os

private let logger = Logger.rokuon("AppFeature")

/// The one place the four features meet. It owns their models and holds every rule that crosses them: a track that ends
/// starts the next playable one, recording pauses playback and keeps it from starting, a removed row that was playing
/// stops, a finished recording joins the list, the files Finder opens play and bring the offer to be the default app,
/// and quitting saves what is under way.
///
/// The features never see each other. They report through closures set in `init`, and the views call this model, never
/// a feature, for anything that touches more than one of them.
@Observable
public final class AppModel {
    public let library: LibraryStore
    public let player: PlayerModel
    public let recorder: RecorderModel
    public let converter: ConverterModel
    /// The offers to make Rokuon the default app for a format. The files Finder opens bring them
    /// (`openFromFinder(_:)`), and the window shows the one that is current.
    public let defaultAppOffers: DefaultAppOffers

    /// The row that is loaded in the player, playing or paused; `nil` whenever the player has no file loaded.
    ///
    /// A file that fails halfway through unloads itself, so the marker leaves the row at once and nothing advances.
    public var nowPlayingID: Track.ID? {
        player.currentURL == nil ? nil : playingTrackID
    }

    /// The row that was last started. It names the playing row only while the player has a file loaded, which is what
    /// `nowPlayingID` checks. Previews set it, because their player and list do not share files.
    var playingTrackID: Track.ID?

    /// Whether the app has been told to quit. From then on nothing new is accepted that quitting could not finish: no
    /// recording, no file added, no conversion queued.
    private(set) var isTerminating = false

    /// More than this many seconds into a track, Previous goes back to its start instead of to the track before.
    private static let restartThreshold: TimeInterval = 3

    @ObservationIgnored private let revealInFinder: @MainActor ([URL]) -> Void
    /// The end of the chain of work the model started by itself: files added from outside the window and recordings.
    /// Each piece waits for the one before it, so rows are added in the order they were asked for.
    @ObservationIgnored private var pendingWork: Task<Void, Never>?

    /// - Parameters:
    ///   - defaultAppOffers: The offers to make Rokuon the default app for a format. There is no default, so that a test
    ///     or a preview cannot get the real ones, which change the person's settings, by leaving it out.
    ///   - reveal: What Show in Finder does with the files. A test passes a closure that writes them down.
    public init(
        library: LibraryStore,
        player: PlayerModel,
        recorder: RecorderModel,
        converter: ConverterModel,
        defaultAppOffers: DefaultAppOffers,
        reveal: @escaping @MainActor ([URL]) -> Void = FinderReveal.reveal,
    ) {
        self.library = library
        self.player = player
        self.recorder = recorder
        self.converter = converter
        self.defaultAppOffers = defaultAppOffers
        revealInFinder = reveal

        // These closures live as long as the features' models do, and the features are owned by this one: they must not
        // keep it alive.
        player.onFinished = { [weak self] in
            self?.trackDidFinish()
        }
        recorder.onWillStart = { [weak self] in
            self?.player.pause()
        }
        recorder.onFinished = { [weak self] url in
            self?.recordingDidFinish(at: url)
        }
    }

    /// The model over the real engines and the real folders, or the folders named by `ROKUON_DATA_DIR`.
    ///
    /// Nothing in a test or a preview calls this: recording on it uses the microphone, its list is the person's own,
    /// and the offers to make Rokuon the default app change the person's real settings.
    public static func live() -> AppModel {
        let library: LibraryStore
        let recorder: RecorderModel
        let converter: ConverterModel
        switch DataLocations(environment: ProcessInfo.processInfo.environment) {
        case .standard:
            library = LibraryStore(persistence: standardPersistence())
            recorder = RecorderModel.live()
            converter = ConverterModel.live()
        case .folder(let libraryFile, let recordings, let converted):
            library = LibraryStore(persistence: FileLibraryPersistence(fileURL: libraryFile))
            recorder = RecorderModel(
                engine: CaptureRecordingEngine(),
                ticker: TimerTicker(),
                directory: { try RokuonDirectories.ensureDirectory(recordings) },
                defaults: .standard,
            )
            converter = ConverterModel(
                engine: AudioFileConversionEngine(),
                fallbackDirectory: { try RokuonDirectories.ensureDirectory(converted) },
            )
        }
        return AppModel(
            library: library,
            player: PlayerModel.live(),
            recorder: recorder,
            converter: converter,
            defaultAppOffers: DefaultAppOffers.live(),
        )
    }

    /// The list in `~/Library/Application Support/Rokuon`. If that folder cannot be made the app still works, with a list
    /// that is not kept, and says why in the log.
    private static func standardPersistence() -> any LibraryPersistence {
        do {
            return try FileLibraryPersistence.standard()
        } catch {
            logger.error("Couldn't prepare the list's folder: \(error.logSummary, privacy: .public)")
            return InMemoryLibraryPersistence()
        }
    }

    // MARK: Launching

    /// Loads the saved list. Safe to call while a file is being opened: adding a file waits for the saved list itself.
    public func start() async {
        await library.load()
    }

    // MARK: Playing

    /// Whether the playback controls work. They do not while a recording is starting, under way or finishing, because
    /// whatever played would be on the recording.
    public var canControlPlayback: Bool {
        !recorder.isBusy
    }

    /// Whether Play/Pause has anything to do: a file is loaded, or there is a row it would start. The window dims the
    /// button and the menu item when there is nothing, which is an empty list or a list whose files are all gone.
    var canPlayPause: Bool {
        canControlPlayback && (player.isActive || trackToStart != nil)
    }

    /// The row Play starts when nothing is loaded: the first selected row, else the first row whose file is there. A
    /// selected row whose file is gone is still chosen, so that playing it says why it cannot play.
    private var trackToStart: Track? {
        library.selectedTracks.first ?? library.firstPlayableTrack
    }

    /// Whether there is a playable track after the one that is loaded.
    public var canGoNext: Bool {
        guard let id = nowPlayingID else { return false }
        return library.playableTrack(after: id) != nil
    }

    /// Whether Previous has anything to do: it restarts the track that is loaded when there is none before it.
    public var canGoPrevious: Bool {
        nowPlayingID != nil
    }

    /// Plays `track` from its start, replacing what played. A file that cannot be played stops playback and shows why;
    /// the list looks at its files again then, so that a row whose file is gone is dimmed.
    public func play(_ track: Track) {
        guard canControlPlayback else { return }
        playingTrackID = track.id
        if !player.play(track.url) {
            library.refreshAvailability()
        }
    }

    /// Pauses what plays and resumes what is paused. With nothing loaded it plays the first selected row, or else the
    /// first row whose file is there.
    public func playPause() {
        guard canControlPlayback else { return }
        if player.isActive {
            player.togglePlayPause()
        } else if let track = trackToStart {
            play(track)
        }
    }

    /// Plays the next playable track. On the last one it does nothing, and that one goes on playing.
    public func next() {
        guard canControlPlayback, let id = nowPlayingID, let next = library.playableTrack(after: id) else { return }
        play(next)
    }

    /// More than three seconds into a track, or with no playable track before it, this goes back to the start of the
    /// track. Otherwise it plays the playable track before it.
    public func previous() {
        guard canControlPlayback, let id = nowPlayingID else { return }
        if player.currentTime > Self.restartThreshold {
            player.restart()
        } else if let previous = library.playableTrack(before: id) {
            play(previous)
        } else {
            player.restart()
        }
    }

    /// The track played to its end: the next playable one starts, and after the last one playback stays stopped. A file
    /// that failed does not come here, so nothing starts after it.
    private func trackDidFinish() {
        guard let id = nowPlayingID, let next = library.playableTrack(after: id) else { return }
        play(next)
    }

    // MARK: The list

    /// Adds the audio files among `urls`, looking inside folders, and with `playFirst` starts the first of them that
    /// could be opened. A file that is already listed gets no second row, and is the one that plays if it comes first.
    ///
    /// It waits for the saved list to be read, so a file opened while the app is still starting joins the saved rows.
    public func open(_ urls: [URL], playFirst: Bool) async {
        guard !isTerminating else { return }
        await add(urls, playFirst: playFirst)
    }

    /// `open(_:playFirst:)` for callers that cannot wait: the window's drop and the Open panel, which File ▸ Open… and
    /// the + button show. The work is kept, so that quitting waits for it. Files added this way bring no offer to make
    /// Rokuon the default app: only `openFromFinder(_:)` does.
    func openInBackground(_ urls: [URL], playFirst: Bool) {
        guard !isTerminating else { return }
        enqueue { [self] in
            await add(urls, playFirst: playFirst)
        }
    }

    /// Adds the files Finder handed to the app, plays the first of them that could be opened, and hands the files that
    /// opened to `defaultAppOffers`, which may offer to make Rokuon the default app for their formats (spec 3.6).
    /// Finder hands files over by three routes, Open With, a double-click and a drop on the Dock icon, and
    /// `AppDelegate` passes them all here once the model exists. A file that cannot be opened brings no offer; one the
    /// list held already does. The work is kept, so that quitting waits for it.
    func openFromFinder(_ urls: [URL]) {
        guard !isTerminating else { return }
        enqueue { [self] in
            let touched = await add(urls, playFirst: true)
            await defaultAppOffers.consider(touched.map(\.url))
        }
    }

    /// The first row a batch touched is the first file opened, whether that is a new row or one that was listed already.
    /// Returns every row the batch touched, in the order the files were named: the files that opened.
    @discardableResult
    private func add(_ urls: [URL], playFirst: Bool) async -> [Track] {
        guard !urls.isEmpty else { return [] }
        let result = await library.add(urls)
        if playFirst, let first = result.touched.first {
            play(first)
        }
        return result.touched
    }

    /// Takes the rows off the list, and stops playback if one of them is loaded. The files are not touched.
    public func remove(_ ids: Set<Track.ID>) {
        if let playing = nowPlayingID, ids.contains(playing) {
            player.stop()
        }
        library.remove(ids)
    }

    public func removeSelection() {
        remove(library.selection)
    }

    // MARK: Converting and showing

    /// Queues the files of `ids` for conversion, in list order. A row whose file is gone is left out.
    public func convert(_ ids: Set<Track.ID>, to format: ConversionFormat) {
        converter.convert(conversionSources(for: ids), to: format)
    }

    public func convertSelection(to format: ConversionFormat) {
        convert(library.selection, to: format)
    }

    /// The files a Convert To menu for `ids` would convert: in list order, without the rows whose file is gone, and none
    /// at all once the app is quitting. The menus hand these to the converter's own items, so they and `convert` agree.
    func conversionSources(for ids: Set<Track.ID>) -> [URL] {
        isTerminating ? [] : presentFiles(of: ids)
    }

    /// Shows the files of `ids` in Finder, in list order. A row whose file is gone has nothing to show.
    public func reveal(_ ids: Set<Track.ID>) {
        revealFiles(presentFiles(of: ids))
    }

    public func revealSelection() {
        reveal(library.selection)
    }

    /// Shows `urls` in Finder: the files of rows, and the files a conversion made, which are not in the list.
    func revealFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        revealInFinder(urls)
    }

    private func presentFiles(of ids: Set<Track.ID>) -> [URL] {
        library.tracks.filter { ids.contains($0.id) && !$0.isMissing }.map(\.url)
    }

    // MARK: Recording

    /// Starts a recording when idle and stops it when recording, and returns once what was recorded is in the list.
    /// Starting pauses playback, and the recording never starts it again.
    public func toggleRecording() async {
        guard !isTerminating else { return }
        await recorder.toggle()
        await waitForPendingWork()
    }

    /// A recording ended and its file has audio in it, whether the person stopped it or it was interrupted. It joins the
    /// list, selected and in view, and does not play.
    private func recordingDidFinish(at url: URL) {
        enqueue { [self] in
            await add([url], playFirst: false)
        }
    }

    // MARK: Quitting

    /// Gets the app ready to go: a recording that is under way is stopped and listed, a conversion is cancelled and its
    /// half-written file removed, and the list is written. Nothing new is accepted from the moment this is called.
    public func prepareForTermination() async {
        isTerminating = true
        await recorder.stop()
        await waitForPendingWork()
        converter.cancel()
        await converter.waitUntilIdle()
        library.flush()
    }

    // MARK: Work the model starts itself

    /// Returns once everything started by `openInBackground`, by `openFromFinder` and by a finished recording has been
    /// added to the list, and the offers for the files Finder opened have been made. Tests use it for the one case no
    /// public call covers: a recording that was interrupted.
    func waitForPendingWork() async {
        var last: Task<Void, Never>?
        while let task = pendingWork, task != last {
            last = task
            await task.value
        }
    }

    private func enqueue(_ work: @escaping () async -> Void) {
        let previous = pendingWork
        pendingWork = Task {
            await previous?.value
            await work()
        }
    }
}
