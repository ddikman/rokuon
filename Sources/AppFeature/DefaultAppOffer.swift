import Foundation
import UniformTypeIdentifiers

/// One question Rokuon can ask: whether to open files of one format by default.
///
/// The format is a content type, named for the person by the extension of the file that was opened, in capitals. Two
/// extensions of one type (`.aif` and `.aiff`) are one format, and an offer made for it keeps the name of the extension
/// that came first.
public nonisolated struct DefaultAppOffer: Equatable, Identifiable, Sendable {
    /// The content type whose default app the offer is about.
    public let type: UTType
    /// What the card calls the format: the opened file's extension in capitals, such as `MP3`.
    public let formatName: String

    /// The offers about one type are one offer, however its extensions are written.
    public var id: String { type.identifier }

    /// The offer's title, which asks the question the two buttons answer.
    public var title: String {
        "Open \(formatName) files in Rokuon by default?"
    }

    public init(type: UTType, formatName: String) {
        self.type = type
        self.formatName = formatName
    }

    /// The offer for the format of the file at `url`, judged by the file's name alone, without opening it. It is `nil`
    /// when the file has no extension, when macOS does not declare a type for the extension, and when the type is not
    /// audio, which is the kind of file Rokuon claims in its Info.plist (`public.audio`).
    public init?(fileAt url: URL) {
        let fileExtension = url.pathExtension
        guard
            !fileExtension.isEmpty,
            let type = UTType(filenameExtension: fileExtension.lowercased()),
            !type.isDynamic,
            type.conforms(to: .audio)
        else {
            return nil
        }
        self.init(type: type, formatName: fileExtension.uppercased())
    }
}
