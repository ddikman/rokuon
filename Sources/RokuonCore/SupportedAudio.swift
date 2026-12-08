import Foundation
import UniformTypeIdentifiers
import os

private let logger = Logger.rokuon("RokuonCore")

/// Which files Rokuon offers to open, judged by name, without opening them.
public enum SupportedAudio {
    /// Extensions to accept although their system type is not always audio. macOS decodes these formats, but an
    /// older system may not know the extension.
    public static let extraExtensions: Set<String> = ["ogg", "oga", "opus", "flac"]

    /// Whether the file's type conforms to `public.audio`, or its extension is one of `extraExtensions`. Whether
    /// macOS can really decode the file is for `AudioFileInfo.load` to say.
    public static func isCandidate(_ url: URL) -> Bool {
        let fileExtension = url.pathExtension.lowercased()
        if extraExtensions.contains(fileExtension) {
            return true
        }
        return UTType(filenameExtension: fileExtension)?.conforms(to: .audio) ?? false
    }

    /// The candidate files among `urls`, in the order the user gave them. A folder stands for the candidates inside
    /// it, found depth-first, with the entries of each folder in Finder's order; each of them is the folder's URL
    /// plus the entry's name. Inside a folder, hidden files and the insides of packages such as `.app` are skipped,
    /// and so are links to folders, which could lead back up the tree.
    ///
    /// What the user named in `urls` is their choice, so it is kept: a hidden file is used, and a link to a folder is
    /// opened. A package named there is skipped, like one found inside a folder.
    ///
    /// Blocking, and as slow as the folder tree is big, so call it off the main actor.
    public static func expand(_ urls: [URL], fileManager: FileManager = .default) -> [URL] {
        urls.flatMap { url in
            candidates(at: url, kind: kind(of: url.resolvingSymlinksInPath()), fileManager: fileManager)
        }
    }

    private static func candidates(at url: URL, kind: Kind, fileManager: FileManager) -> [URL] {
        switch kind {
        case .folder:
            children(of: url, fileManager: fileManager)
                .flatMap {
                    candidates(at: $0.url, kind: $0.kind, fileManager: fileManager)
                }
        case .package:
            []
        case .file:
            isCandidate(url) ? [url] : []
        }
    }

    /// The visible entries of a folder in Finder's order. The listing is by path rather than URL: that follows a link
    /// to the folder, and keeps the URLs under the folder URL as given instead of its resolved path.
    private static func children(of folder: URL, fileManager: FileManager) -> [(url: URL, kind: Kind)] {
        let names: [String]
        do {
            names = try fileManager.contentsOfDirectory(atPath: folder.path)
        } catch {
            logger.error("Couldn't list \(folder.lastPathComponent): \(String(describing: error), privacy: .public)")
            return []
        }

        let namesInFinderOrder = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return namesInFinderOrder.compactMap { name in
            let url = folder.appendingPathComponent(name)
            guard let values = resourceValues(of: url), values.isHidden != true else {
                return nil
            }
            return (url, kind(from: values))
        }
    }

    private enum Kind {
        case file
        case folder
        case package
    }

    private static func resourceValues(of url: URL) -> URLResourceValues? {
        try? url.resourceValues(forKeys: [.isHiddenKey, .isDirectoryKey, .isPackageKey])
    }

    private static func kind(of url: URL) -> Kind {
        guard let values = resourceValues(of: url) else {
            return .file
        }
        return kind(from: values)
    }

    /// What the item itself is. A link counts as a file, whatever it points to.
    private static func kind(from values: URLResourceValues) -> Kind {
        if values.isPackage == true {
            return .package
        }
        return values.isDirectory == true ? .folder : .file
    }
}
