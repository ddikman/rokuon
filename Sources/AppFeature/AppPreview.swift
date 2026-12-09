import ConverterFeature
import Foundation
import LibraryFeature
import PlayerFeature
import RecorderFeature
import UniformTypeIdentifiers

public extension AppModel {
    /// The states the whole window is drawn in for review.
    nonisolated enum PreviewState: CaseIterable, Sendable {
        /// Nothing listed, nothing playing.
        case empty
        /// The four rows of spec 4.3, the third one loaded and shown paused, as the spec draws it.
        case playing
        /// The playing state, with the offer for the playing row's format, MP3, as after Finder opened it.
        case defaultAppOffer
        /// A recording under way, the third row paused behind it.
        case recording
        /// A conversion running, file 2 of 5.
        case converting
        /// The recorder was turned away by the microphone setting.
        case microphoneDenied
    }

    /// A model in `state`, made of the features' own preview models. It has no engine behind it that does anything: it
    /// opens no file, makes no sound, uses no microphone, writes nothing, shows nothing in Finder, and changes no
    /// default app.
    ///
    /// The player and the list do not share a file here, so the row that plays is named by hand. Nothing in a preview
    /// moves: a track is held paused, because a playing row's marker moves and a picture of something that moves is never
    /// the same twice. The recorder's clock does not run, and the conversion shows the one moment.
    static func preview(_ state: PreviewState) -> AppModel {
        let library = LibraryStore.preview(
            state == .empty ? [] : LibraryStore.sampleRows,
            selected: state == .playing || state == .defaultAppOffer ? [Self.previewPlayingRow] : [],
        )
        let model = AppModel(
            library: library,
            player: previewPlayer(for: state),
            recorder: previewRecorder(for: state),
            converter: previewConverter(for: state),
            defaultAppOffers: previewOffers(for: state),
            reveal: { _ in },
        )
        if model.player.currentURL != nil, library.tracks.indices.contains(Self.previewPlayingRow) {
            model.playingTrackID = library.tracks[Self.previewPlayingRow].id
        }
        return model
    }

    /// `stole-money.mp3`, the third row of the sample list.
    private static var previewPlayingRow: Int { 2 }

    private static func previewPlayer(for state: PreviewState) -> PlayerModel {
        switch state {
        case .empty, .microphoneDenied: PlayerModel.preview(status: .idle)
        case .playing, .defaultAppOffer, .recording, .converting: PlayerModel.preview(status: .paused)
        }
    }

    private static func previewRecorder(for state: PreviewState) -> RecorderModel {
        switch state {
        case .recording: RecorderModel.preview(status: .recording)
        case .microphoneDenied: RecorderModel.preview(status: .idle, needsMicrophoneAccess: true)
        case .empty, .playing, .defaultAppOffer, .converting: RecorderModel.preview(status: .idle)
        }
    }

    /// The offer is the playing row's own format: the third row of the sample list is `stole-money.mp3`.
    private static func previewOffers(for state: PreviewState) -> DefaultAppOffers {
        guard state == .defaultAppOffer else { return .preview([]) }
        return .preview([DefaultAppOffer(type: .mp3, formatName: "MP3")])
    }

    private static func previewConverter(for state: PreviewState) -> ConverterModel {
        guard state == .converting else { return ConverterModel.preview(.idle) }
        let progress = ConverterModel.Progress(
            index: 2,
            total: 5,
            fileName: LibraryStore.sampleRows[1].name,
            fraction: 0.3,
        )
        return ConverterModel.preview(.running(progress))
    }
}
