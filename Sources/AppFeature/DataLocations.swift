import Foundation

/// Where the live app keeps what it writes: the list, its recordings, and the files a conversion cannot put beside their
/// sources.
///
/// By default these are the person's own folders, under `~/Library/Application Support` and `~/Music`. With
/// `ROKUON_DATA_DIR` set, all three are inside that one folder instead, which is how the app is tried out without
/// touching the real list or the Music folder.
///
/// Choosing is a pure function of the environment: nothing is made on disk until the app writes there.
nonisolated enum DataLocations: Equatable, Sendable {
    /// The person's own folders, which `FileLibraryPersistence.standard()`, `RokuonDirectories.recordings()` and
    /// `RokuonDirectories.converted()` know how to find.
    case standard
    /// Everything inside the folder `ROKUON_DATA_DIR` names.
    case folder(library: URL, recordings: URL, converted: URL)

    static let environmentKey = "ROKUON_DATA_DIR"

    /// A variable that is missing, empty or only whitespace means the standard folders.
    init(environment: [String: String]) {
        guard
            let value = environment[Self.environmentKey]?.trimmingCharacters(in: .whitespacesAndNewlines),
            !value.isEmpty
        else {
            self = .standard
            return
        }
        let root = URL(fileURLWithPath: value, isDirectory: true)
        self = .folder(
            library: root.appendingPathComponent("library.json", isDirectory: false),
            recordings: root.appendingPathComponent("Recordings", isDirectory: true),
            converted: root.appendingPathComponent("Converted", isDirectory: true),
        )
    }
}
