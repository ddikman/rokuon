import ConverterFeature
import DesignSystem
import LibraryFeature
import SwiftUI

/// The window's content, top to bottom as in spec 4.3: the header, the playlist, the conversion strip and the footer.
/// The offer to make Rokuon the default app for a format (spec 3.6) is a card between the playlist and the conversion
/// strip, there only while an offer is current.
///
/// It reads `AppModel` and calls it, and decides nothing itself. A file dropped anywhere on the window is added to the
/// list, Space on the list plays and pauses, and the window asks the model to load the saved list when it appears.
public struct RootView: View {
    private let model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 0) {
            HeaderView(model: model)
            Hairline()
            PlaylistHeader(onAdd: addFiles)
            LibraryView(
                store: model.library,
                nowPlayingID: model.nowPlayingID,
                isPlaying: model.player.status == .playing,
                onPlay: { model.play($0) },
                onDelete: { model.remove($0) },
            ) { ids in
                RowMenu(model: model, ids: ids)
            }
            .onKeyPress(.space, phases: .down) { spaceOnTheList($0) }
            if let message = model.library.statusMessage {
                InlineNotice(message, actionTitle: "Dismiss") {
                    model.library.dismissStatus()
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Theme.Spacing.l)
                .padding(.vertical, Theme.Spacing.s)
            }
            if let offer = model.defaultAppOffers.current {
                DefaultAppOfferNotice(
                    offer: offer,
                    onSwitch: { model.defaultAppOffers.switchDefault() },
                    onLeave: { model.defaultAppOffers.leaveAsIs() },
                )
                // A new view per offer, so keyboard focus never carries over from an answered offer to the next one.
                .id(offer.id)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Theme.Spacing.l)
                .padding(.vertical, Theme.Spacing.s)
            }
            ConversionStatusBar(model: model.converter) { model.revealFiles($0) }
            Hairline()
            FooterView(model: model)
        }
        .background(Theme.Palette.background)
        // The title strip reaches the top edge of the window, under the traffic lights.
        .ignoresSafeArea(.container, edges: .top)
        .dropDestination(for: URL.self) { urls, _ in
            openDropped(urls)
        }
        .task {
            await model.start()
        }
    }

    private func addFiles() {
        OpenPanel.present { model.openInBackground($0, playFirst: false) }
    }

    /// Space plays and pauses, as the Controls menu's item does, and it needs this second route: with the list focused,
    /// which is where a click on a row leaves the keyboard, AppKit turns a bare Space into a click on the list's table
    /// and never asks the menu. The handler sits on the list and not on the window, so it can never take Space from a
    /// focused button.
    ///
    /// Only the press counts, not the repeats of a key held down, and only a bare Space, the key of the menu item. When
    /// Play/Pause has nothing to do, such as while a recording is under way, the key goes on.
    private func spaceOnTheList(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.shift, .control, .option, .command]), model.canPlayPause else {
            return .ignored
        }
        model.playPause()
        return .handled
    }

    /// A drop on the window adds what was dropped and plays nothing. Only files count: a link dragged from a browser is
    /// not one.
    private func openDropped(_ urls: [URL]) -> Bool {
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty else { return false }
        model.openInBackground(files, playFirst: false)
        return true
    }
}

/// `PLAYLIST` on the left and the button that adds files on the right.
private struct PlaylistHeader: View {
    let onAdd: () -> Void

    var body: some View {
        HStack {
            SectionLabel("PLAYLIST")
            Spacer(minLength: Theme.Spacing.m)
            CircleIconButton(systemImage: "plus", label: "Add files", size: .small, action: onAdd)
        }
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.vertical, Theme.Spacing.s)
    }
}

/// The context menu of the rows it was opened on.
private struct RowMenu: View {
    let model: AppModel
    let ids: Set<Track.ID>

    var body: some View {
        Button("Play") {
            if let track = model.library.tracks.first(where: { ids.contains($0.id) }) {
                model.play(track)
            }
        }
        .disabled(!model.canControlPlayback)
        Menu("Convert To") {
            ConvertMenuItems(sources: model.conversionSources(for: ids), model: model.converter)
        }
        Button("Show in Finder") {
            model.reveal(ids)
        }
        Button("Remove from List") {
            model.remove(ids)
        }
    }
}
