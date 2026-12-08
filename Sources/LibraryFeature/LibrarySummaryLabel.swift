import DesignSystem
import SwiftUI

/// The footer line of the list, such as `4 tracks · 50 sec`.
public struct LibrarySummaryLabel: View {
    private let store: LibraryStore

    public init(store: LibraryStore) {
        self.store = store
    }

    public var body: some View {
        Text(store.summary)
            .rokuonText(.caption, color: Theme.Palette.textMuted)
    }
}
