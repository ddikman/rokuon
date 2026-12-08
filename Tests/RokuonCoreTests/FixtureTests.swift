import Foundation
import RokuonTestSupport
import Testing

/// `Fixture.canDecode` is what lets the tests of Ogg Vorbis and Opus run only on a system that can decode them, so it
/// has to say no, and not throw, for what cannot be opened.
struct FixtureTests {
    @Test func aFileTheSystemCanDecodeCanBeDecoded() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let tone = try ToneFile.make(.wav16, in: directory.url)

        #expect(Fixture.canDecode(tone))
        #expect(try Fixture.canDecode(Fixture.mp3))
    }

    @Test func aFileThatIsNotAudioCannotBeDecoded() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let notAudio = directory.url.appendingPathComponent("tone.ogg")
        try Data("This is a text file, not audio.\n".utf8).write(to: notAudio)

        #expect(!Fixture.canDecode(notAudio))
    }

    @Test func aFileThatIsNotThereCannotBeDecoded() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }

        #expect(!Fixture.canDecode(directory.url.appendingPathComponent("missing.opus")))
    }

    /// A missing fixture is a broken test support bundle, not a system that cannot decode: the getters say so.
    @Test func everyFixtureIsInTheBundle() throws {
        #expect(try Fixture.mp3.lastPathComponent == "tone.mp3")
        #expect(try Fixture.oggVorbis.lastPathComponent == "tone.ogg")
        #expect(try Fixture.opus.lastPathComponent == "tone.opus")
    }
}
