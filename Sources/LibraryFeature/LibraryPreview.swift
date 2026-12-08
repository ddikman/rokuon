import Foundation

/// Stores for `#Preview`, the preview renderer and other modules' tests: the list in each visual state, with no disk
/// behind it.
extension LibraryStore {
    /// The four rows of spec 4.3. Together they last 50 seconds.
    public static let sampleRows: [(name: String, duration: TimeInterval)] = [
        ("1001record261207193739.m4a", 19),
        ("1001record261207193856.m4a", 5),
        ("stole-money.mp3", 13),
        ("stole-money.mp3", 13),
    ]

    /// A store already holding `rows`, in order, with each file's name and length. `missing` and `selected` are the
    /// zero-based positions of the rows to mark as missing and to select; a position outside `rows` is ignored.
    ///
    /// The files do not exist. The store is loaded already: calling `load()` on it would look for them and find every
    /// row missing.
    public static func preview(
        _ rows: [(name: String, duration: TimeInterval)] = LibraryStore.sampleRows,
        missing: Set<Int> = [],
        selected: Set<Int> = [],
    ) -> LibraryStore {
        let tracks = rows.enumerated()
            .map { index, row in
                Track(
                    url: URL(fileURLWithPath: "/Preview/\(index + 1)/\(row.name)", isDirectory: false),
                    duration: row.duration,
                    isMissing: missing.contains(index),
                )
            }
        let store = LibraryStore(persistence: InMemoryLibraryPersistence(tracks: tracks), tracks: tracks)
        store.selection = Set(selected.compactMap { tracks.indices.contains($0) ? tracks[$0].id : nil })
        return store
    }
}
