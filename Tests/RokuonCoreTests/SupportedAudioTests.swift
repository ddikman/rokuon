import Foundation
import RokuonCore
import RokuonTestSupport
import Testing

struct SupportedAudioTests {
    @Test func extraExtensionsAreTheOnesTheSystemTypesMiss() {
        #expect(SupportedAudio.extraExtensions == ["ogg", "oga", "opus", "flac"])
    }

    /// The files do not exist: a candidate is judged by its name alone.
    @Test(
        arguments: [
            ("a.wav", true),
            ("a.MP3", true),
            ("a.m4a", true),
            ("a.aiff", true),
            ("a.flac", true),
            ("a.ogg", true),
            ("a.opus", true),
            ("a.caf", true),
            ("A.OGG", true),
            ("a.txt", false),
            ("a.mp4", false),
            ("a.mov", false),
            ("a.pdf", false),
            ("noextension", false),
        ]
    )
    func isCandidate(name: String, expected: Bool) {
        #expect(SupportedAudio.isCandidate(URL(fileURLWithPath: "/nowhere/\(name)")) == expected)
    }

    // MARK: expand

    @Test func expandsAFolderDepthFirstInNameOrder() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let root = directory.url
        try createFiles(
            ["b.wav", "a.wav", ".hidden.wav", "notes.txt", "sub/c.mp3", "Thing.app/Contents/x.wav"],
            in: root,
        )

        let expanded = SupportedAudio.expand([root])

        #expect(paths(of: expanded, in: root) == ["a.wav", "b.wav", "sub/c.mp3"])
    }

    @Test func sortsEntriesTheWayFinderDoes() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let root = directory.url
        try createFiles(["track 10.wav", "track 2.wav", "Track 1.wav", "b/z.wav", "a/y.wav", "c.wav"], in: root)

        let expanded = SupportedAudio.expand([root])

        #expect(
            paths(of: expanded, in: root) == [
                "a/y.wav", "b/z.wav", "c.wav", "Track 1.wav", "track 2.wav", "track 10.wav",
            ]
        )
    }

    @Test func keepsFilesPassedDirectlyInTheOrderGiven() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let root = directory.url
        try createFiles(["b.wav", "a.wav", "c.mp3"], in: root)
        let given = ["c.mp3", "b.wav", "a.wav"].map { root.appendingPathComponent($0) }

        #expect(SupportedAudio.expand(given) == given)
    }

    @Test func dropsFilesThatAreNotCandidates() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let root = directory.url
        try createFiles(["a.wav", "notes.txt", "movie.mov", "c.mp3"], in: root)
        let given = ["a.wav", "notes.txt", "movie.mov", "c.mp3"].map { root.appendingPathComponent($0) }

        let expanded = SupportedAudio.expand(given)

        #expect(paths(of: expanded, in: root) == ["a.wav", "c.mp3"])
    }

    @Test func givesNothingForNothing() {
        #expect(SupportedAudio.expand([]).isEmpty)
    }

    @Test func keepsTheOrderOfMixedFilesAndFolders() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let root = directory.url
        try createFiles(["loose.wav", "album/2.wav", "album/1.wav", "single.flac"], in: root)
        let given = ["single.flac", "album", "loose.wav"].map { root.appendingPathComponent($0) }

        let expanded = SupportedAudio.expand(given)

        #expect(paths(of: expanded, in: root) == ["single.flac", "album/1.wav", "album/2.wav", "loose.wav"])
    }

    /// Asked for a hidden file by name, the user means it; only folders skip hidden files.
    @Test func keepsAHiddenFilePassedDirectly() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let root = directory.url
        try createFiles([".hidden.wav"], in: root)
        let given = [root.appendingPathComponent(".hidden.wav")]

        #expect(SupportedAudio.expand(given) == given)
    }

    @Test func skipsAPackagePassedDirectly() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let root = directory.url
        try createFiles(["Thing.app/Contents/x.wav"], in: root)

        #expect(SupportedAudio.expand([root.appendingPathComponent("Thing.app")]).isEmpty)
    }

    /// A link to a folder inside a folder is never followed, so a link back up the tree cannot loop. A link to a
    /// file is a file.
    @Test func doesNotFollowLinksToFoldersInsideAFolder() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let root = directory.url
        try createFiles(["real.wav", "sub/inner.wav"], in: root)
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("sub/loop"),
            withDestinationURL: root,
        )
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("alias.wav"),
            withDestinationURL: root.appendingPathComponent("real.wav"),
        )

        let expanded = SupportedAudio.expand([root])

        #expect(paths(of: expanded, in: root) == ["alias.wav", "real.wav", "sub/inner.wav"])
    }

    /// A link the user passed in on purpose, such as a dropped folder link, is followed once.
    @Test func followsALinkToAFolderPassedDirectly() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let root = directory.url
        try createFiles(["album/1.wav", "album/2.wav"], in: root)
        let link = root.appendingPathComponent("shortcut")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root.appendingPathComponent("album"))

        let expanded = SupportedAudio.expand([link])

        #expect(paths(of: expanded, in: root) == ["shortcut/1.wav", "shortcut/2.wav"])
    }

    // MARK: helpers

    /// Creates empty files, and the folders above them, under `root`.
    private func createFiles(_ relativePaths: [String], in root: URL) throws {
        for relativePath in relativePaths {
            let url = root.appendingPathComponent(relativePath)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true,
            )
            try Data().write(to: url)
        }
    }

    /// The URLs as paths relative to `root`, so a test reads as a list of names.
    private func paths(of urls: [URL], in root: URL) -> [String] {
        urls.map { url in
            let prefix = root.path + "/"
            return url.path.hasPrefix(prefix) ? String(url.path.dropFirst(prefix.count)) : url.path
        }
    }
}
