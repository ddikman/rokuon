import AppKit
import DesignSystem
import SwiftUI

/// The list of tracks: a native list, so selection, the arrow keys, ⌘A and dragging to reorder behave as in any Mac
/// list, drawn entirely from the design tokens. A row can also be dragged out to Finder or another app, which is
/// handed a copy of the file.
///
/// What a row does is for the caller to decide. `onPlay` is called for a double-click or Return, with the first of the
/// rows it was done to; `onDelete` for the Delete key; and `rowMenu` fills the context menu for the rows it is opened
/// on. With no tracks the list shows the empty state instead.
public struct LibraryView<RowMenu: View>: View {
    @Bindable private var store: LibraryStore
    private let nowPlayingID: Track.ID?
    private let isPlaying: Bool
    private let onPlay: (Track) -> Void
    private let onDelete: (Set<Track.ID>) -> Void
    private let rowMenu: (Set<Track.ID>) -> RowMenu

    /// `nowPlayingID` is the track the player has loaded, and `isPlaying` whether it is running or paused.
    public init(
        store: LibraryStore,
        nowPlayingID: Track.ID?,
        isPlaying: Bool,
        onPlay: @escaping (Track) -> Void,
        onDelete: @escaping (Set<Track.ID>) -> Void,
        @ViewBuilder rowMenu: @escaping (Set<Track.ID>) -> RowMenu,
    ) {
        self.store = store
        self.nowPlayingID = nowPlayingID
        self.isPlaying = isPlaying
        self.onPlay = onPlay
        self.onDelete = onDelete
        self.rowMenu = rowMenu
    }

    public var body: some View {
        if store.tracks.isEmpty {
            EmptyState(title: "Nothing here yet", message: "Drop audio files here, or press Record.")
        } else {
            list
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            List(selection: $store.selection) {
                ForEach(Array(store.tracks.enumerated()), id: \.element.id) { index, track in
                    TrackRow(
                        track: track,
                        position: index + 1,
                        isNowPlaying: track.id == nowPlayingID,
                        isPlaying: isPlaying,
                        isSelected: store.selection.contains(track.id),
                    )
                    .background { HideSystemSelectionHighlight() }
                    .draggable(track.url)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                .onMove { store.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.plain)
            // The height the list assumes for a row it has not drawn yet. Every row is exactly this tall, so the guess
            // is never wrong and `scrollTo` lands on its row however far down it is.
            .environment(\.defaultMinListRowHeight, TrackRow.height)
            .scrollContentBackground(.hidden)
            .contextMenu(forSelectionType: Track.ID.self) { ids in
                // An empty set means the menu was opened on the empty part of the list, where there is nothing to act on.
                if !ids.isEmpty {
                    rowMenu(ids)
                }
            } primaryAction: { ids in
                if let track = store.tracks.first(where: { ids.contains($0.id) }) {
                    onPlay(track)
                }
            }
            .onDeleteCommand {
                if !store.selection.isEmpty {
                    onDelete(store.selection)
                }
            }
            .onChange(of: store.scrollTarget, initial: true) { _, target in
                guard let target else { return }
                proxy.scrollTo(target)
                store.scrollTarget = nil
            }
        }
    }
}

/// Switches off the highlight that the list draws behind a selected row on its own.
///
/// A SwiftUI `List` is an `NSTableView` underneath, and its highlight is the system's: the accent colour with white
/// text while the window is in front, a grey while it is not, and neither is one of our tokens. `TrackRow` draws the
/// selected row itself, so this view, put in a row, climbs to the table and sets its `selectionHighlightStyle` to
/// `.none`. The table still selects, so the keyboard, ⌘A and the context menu keep working; it just paints nothing.
///
/// Checked by rendering a selected row with and without it: without, a square band shows behind the row; with it, only
/// `TrackRow`'s own rounded background does, also when the row is told it is emphasized, as in a window in front. Once
/// set, SwiftUI does not set it back when the list changes. If a later macOS stops this from working, the
/// `library-list` scene shows it at once, as a band behind the selected row.
private struct HideSystemSelectionHighlight: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        Switch()
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view as? Switch)?.hideHighlight()
    }

    private final class Switch: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            hideHighlight()
        }

        /// Does nothing until the row is in the table: SwiftUI also measures a row in a view of its own.
        func hideHighlight() {
            guard let table = enclosingTableView, table.selectionHighlightStyle != .none else { return }
            table.selectionHighlightStyle = .none
        }

        private var enclosingTableView: NSTableView? {
            var view = superview
            while let current = view {
                if let table = current as? NSTableView {
                    return table
                }
                view = current.superview
            }
            return nil
        }
    }
}
