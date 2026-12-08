import Foundation

/// One row of the list: an audio file the user added, remembered between launches.
public nonisolated struct Track: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    /// Where the file is. The library keeps it with symbolic links resolved, so one file has one URL.
    public var url: URL
    /// A bookmark of the file, to find it again if the user moves or renames it. `nil` when none could be made.
    public var bookmark: Data?
    /// The length in seconds, read when the file was added. `nil` when it is not known.
    public var duration: TimeInterval?
    /// Whether the file was not found the last time the library looked. It is not saved: loading works it out again.
    public var isMissing = false

    /// The file's name with its extension, as the list shows it.
    public var displayName: String { url.lastPathComponent }

    public init(
        id: UUID = UUID(),
        url: URL,
        bookmark: Data? = nil,
        duration: TimeInterval? = nil,
        isMissing: Bool = false,
    ) {
        self.id = id
        self.url = url
        self.bookmark = bookmark
        self.duration = duration
        self.isMissing = isMissing
    }

    /// What is saved. `isMissing` is left out on purpose.
    private enum CodingKeys: String, CodingKey {
        case id, url, bookmark, duration
    }
}
