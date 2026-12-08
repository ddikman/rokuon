import ConverterFeature
import Foundation
import RokuonTestSupport
import Testing

struct ConversionDestinationTests {
    /// Makes an empty file, standing in for a source or an existing output. The destination rules look at names only.
    @discardableResult
    private func touch(_ name: String, in directory: URL) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data().write(to: url)
        return url
    }

    /// A fallback that fails the test if it is asked for a folder.
    private static let fallbackNotNeeded: () throws -> URL = {
        Issue.record("The fallback folder was asked for although the source's folder can be written to.")
        throw ConversionError.writeFailed("unused")
    }

    @Test func outputGoesNextToTheSourceWithTheNewExtension() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try touch("a.mp3", in: directory.url)

        let resolved = try ConversionDestination.resolve(
            source: source,
            format: .wav,
            fallbackDirectory: Self.fallbackNotNeeded,
        )

        #expect(resolved.url == directory.url.appendingPathComponent("a.wav"))
        #expect(!resolved.usedFallback)
    }

    @Test(
        arguments: [
            (ConversionFormat.wav, "a.wav"),
            (ConversionFormat.aiff, "a.aiff"),
            (ConversionFormat.m4aAAC, "a.m4a"),
            (ConversionFormat.appleLossless, "a.m4a"),
            (ConversionFormat.flac, "a.flac"),
        ]
    )
    func extensionFollowsTheFormat(format: ConversionFormat, expected: String) throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try touch("a.ogg", in: directory.url)

        let resolved = try ConversionDestination.resolve(
            source: source,
            format: format,
            fallbackDirectory: Self.fallbackNotNeeded,
        )

        #expect(resolved.url == directory.url.appendingPathComponent(expected))
    }

    /// Only the last dot starts the extension, so the rest of a dotted name stays.
    @Test func dotsInTheNameStay() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try touch("my.take.mp3", in: directory.url)

        let resolved = try ConversionDestination.resolve(
            source: source,
            format: .flac,
            fallbackDirectory: Self.fallbackNotNeeded,
        )

        #expect(resolved.url == directory.url.appendingPathComponent("my.take.flac"))
    }

    @Test func aTakenNameGetsANumber() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try touch("a.mp3", in: directory.url)
        try touch("a.wav", in: directory.url)

        let resolved = try ConversionDestination.resolve(
            source: source,
            format: .wav,
            fallbackDirectory: Self.fallbackNotNeeded,
        )

        #expect(resolved.url == directory.url.appendingPathComponent("a 2.wav"))
        #expect(!resolved.usedFallback)
    }

    /// The source itself is what is in the way, so a WAV converted to WAV never aims at its own name.
    @Test func aSourceOfTheSameKindIsNeverTheDestination() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try touch("a.wav", in: directory.url)

        let resolved = try ConversionDestination.resolve(
            source: source,
            format: .wav,
            fallbackDirectory: Self.fallbackNotNeeded,
        )

        #expect(resolved.url == directory.url.appendingPathComponent("a 2.wav"))
    }

    /// AAC and Apple Lossless share `.m4a`, so converting a file to the other one must not take its name either.
    @Test func aSourceWithTheSameExtensionButAnotherFormatIsNeverTheDestination() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try touch("a.m4a", in: directory.url)

        let resolved = try ConversionDestination.resolve(
            source: source,
            format: .appleLossless,
            fallbackDirectory: Self.fallbackNotNeeded,
        )

        #expect(resolved.url == directory.url.appendingPathComponent("a 2.m4a"))
    }

    @Test func numbersCountUpPastTakenOnes() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try touch("a.mp3", in: directory.url)
        try touch("a.wav", in: directory.url)
        try touch("a 2.wav", in: directory.url)

        let resolved = try ConversionDestination.resolve(
            source: source,
            format: .wav,
            fallbackDirectory: Self.fallbackNotNeeded,
        )

        #expect(resolved.url == directory.url.appendingPathComponent("a 3.wav"))
    }

    /// Makes a folder that cannot be written to, runs `body`, and makes the folder writable again so the temporary
    /// directory around it can be removed.
    private func withReadOnlyFolder(
        named name: String,
        in directory: URL,
        _ body: (URL) throws -> Void,
    ) throws {
        let folder = directory.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        try touch("a.mp3", in: folder)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        try body(folder)
    }

    @Test func aReadOnlySourceFolderSendsTheOutputToTheFallback() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let fallback = directory.url.appendingPathComponent("fallback", isDirectory: true)
        try FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: false)

        try withReadOnlyFolder(named: "locked", in: directory.url) { folder in
            let resolved = try ConversionDestination.resolve(
                source: folder.appendingPathComponent("a.mp3"),
                format: .wav,
                fallbackDirectory: { fallback },
            )

            #expect(resolved.url == fallback.appendingPathComponent("a.wav"))
            #expect(resolved.usedFallback)
        }
    }

    @Test func theNameIsMadeUniqueInTheFallbackToo() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let fallback = directory.url.appendingPathComponent("fallback", isDirectory: true)
        try FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: false)
        try touch("a.wav", in: fallback)

        try withReadOnlyFolder(named: "locked", in: directory.url) { folder in
            let resolved = try ConversionDestination.resolve(
                source: folder.appendingPathComponent("a.mp3"),
                format: .wav,
                fallbackDirectory: { fallback },
            )

            #expect(resolved.url == fallback.appendingPathComponent("a 2.wav"))
            #expect(resolved.usedFallback)
        }
    }

    /// When even the fallback folder cannot be made, the file is reported as one that could not be written, with the
    /// name it would have had.
    @Test func aFallbackThatCannotBeMadeIsAWriteFailure() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }

        try withReadOnlyFolder(named: "locked", in: directory.url) { folder in
            #expect(throws: ConversionError.writeFailed("a.flac")) {
                try ConversionDestination.resolve(
                    source: folder.appendingPathComponent("a.mp3"),
                    format: .flac,
                    fallbackDirectory: { throw CocoaError(.fileWriteNoPermission) },
                )
            }
        }
    }
}
