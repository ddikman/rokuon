import DesignSystem
import LibraryFeature
import SwiftUI

/// The scenes of `LibraryFeature`, each the size of the list's part of the window.
enum LibraryScenes {
    static var all: [PreviewScene] {
        [
            // The four rows of spec 4.3: the third is the track the player has, the second is selected.
            scene("library-list") { LibrarySceneContent(store: .preview(selected: [1]), nowPlayingRow: 2) },
            scene("library-empty") { LibrarySceneContent(store: .preview([]), nowPlayingRow: nil) },
            scene("library-missing") { LibrarySceneContent(store: .preview(missing: [1]), nowPlayingRow: nil) },
        ]
    }

    private static func scene<Content: View>(
        _ name: String,
        content: @escaping () -> Content,
    ) -> PreviewScene {
        PreviewScene(name: name, size: CGSize(width: 400, height: 360), view: { AnyView(content()) })
    }
}

/// The list as it sits in the window, with its footer line, so the summary can be looked at too.
///
/// The player is shown paused: a playing marker moves, and a picture of something that moves never settles.
private struct LibrarySceneContent: View {
    let store: LibraryStore
    let nowPlayingRow: Int?

    var body: some View {
        VStack(spacing: 0) {
            LibraryView(
                store: store,
                nowPlayingID: nowPlayingRow.flatMap { store.tracks.indices.contains($0) ? store.tracks[$0].id : nil },
                isPlaying: false,
                onPlay: { _ in },
                onDelete: { _ in },
            ) { _ in
                EmptyView()
            }
            Hairline()
            HStack {
                LibrarySummaryLabel(store: store)
                Spacer()
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.vertical, Theme.Spacing.m)
        }
    }
}
