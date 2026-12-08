import Foundation
import RokuonCore
import RokuonTestSupport
import Testing

struct FileNamingTests {
    @Test(
        arguments: [
            // Nothing in the way: the name is kept.
            ([String](), "a.wav", "a.wav"),
            (["other.wav"], "a.wav", "a.wav"),
            // The first free number from 2 is used, and the number goes before the extension.
            (["a.wav"], "a.wav", "a 2.wav"),
            (["a.wav", "a 2.wav"], "a.wav", "a 3.wav"),
            (["a.wav", "a 3.wav"], "a.wav", "a 2.wav"),
            // No extension.
            (["a"], "a", "a 2"),
            // Only the last dot starts the extension.
            (["my.take.wav"], "my.take.wav", "my.take 2.wav"),
            // A name that already ends in a number is numbered again, never edited.
            (["take 2.wav"], "take 2.wav", "take 2 2.wav"),
        ]
    )
    func uniqueURL(existing: [String], requested: String, expected: String) throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        for name in existing {
            try Data().write(to: directory.url.appendingPathComponent(name))
        }
        let requestedURL = directory.url.appendingPathComponent(requested)

        let unique = FileNaming.uniqueURL(for: requestedURL)

        #expect(unique == directory.url.appendingPathComponent(expected))
    }

    /// A folder in the way counts as taken, like a file would.
    @Test func uniqueURLAvoidsAFolder() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        try FileManager.default.createDirectory(
            at: directory.url.appendingPathComponent("a.wav"),
            withIntermediateDirectories: false,
        )

        let unique = FileNaming.uniqueURL(for: directory.url.appendingPathComponent("a.wav"))

        #expect(unique == directory.url.appendingPathComponent("a 2.wav"))
    }

    /// A link that points nowhere is in the way too: `fileExists` follows it and finds nothing, but a writer that claims
    /// the name finds the link there, so the name is not free. The link is left as it was.
    @Test func uniqueURLAvoidsALinkThatPointsNowhere() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let link = directory.url.appendingPathComponent("a.wav")
        let target = directory.url.appendingPathComponent("nowhere.wav")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        let unique = FileNaming.uniqueURL(for: link)

        #expect(unique == directory.url.appendingPathComponent("a 2.wav"))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == target.path)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.url.path) == ["a.wav"])
    }

    /// The same for the next names in line: `a.wav` is a file and `a 2.wav` is a link that points nowhere.
    @Test func uniqueURLSkipsALinkThatPointsNowhereOnTheWay() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        try Data().write(to: directory.url.appendingPathComponent("a.wav"))
        try FileManager.default.createSymbolicLink(
            at: directory.url.appendingPathComponent("a 2.wav"),
            withDestinationURL: directory.url.appendingPathComponent("nowhere.wav"),
        )

        let unique = FileNaming.uniqueURL(for: directory.url.appendingPathComponent("a.wav"))

        #expect(unique == directory.url.appendingPathComponent("a 3.wav"))
    }

    /// A link to something that is there is taken, as it always was.
    @Test func uniqueURLAvoidsALinkToAFile() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let real = directory.url.appendingPathComponent("real.wav")
        try Data().write(to: real)
        let link = directory.url.appendingPathComponent("a.wav")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

        #expect(FileNaming.uniqueURL(for: link) == directory.url.appendingPathComponent("a 2.wav"))
    }

    /// Choosing a name creates nothing and touches nothing.
    @Test func uniqueURLLeavesTheFolderAsItWas() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let existing = directory.url.appendingPathComponent("a.wav")
        try Data("keep me".utf8).write(to: existing)

        let unique = FileNaming.uniqueURL(for: existing)

        #expect(!FileManager.default.fileExists(atPath: unique.path))
        #expect(try Data(contentsOf: existing) == Data("keep me".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.url.path) == ["a.wav"])
    }

    @Test(
        arguments: [
            (
                DateComponents(year: 2026, month: 12, day: 8, hour: 14, minute: 32, second: 10),
                "Recording 2026-12-08 at 14.32.10",
            ),
            (
                DateComponents(year: 2026, month: 1, day: 5, hour: 9, minute: 3, second: 7),
                "Recording 2026-01-05 at 09.03.07",
            ),
            (
                DateComponents(year: 2026, month: 7, day: 31, hour: 0, minute: 0, second: 0),
                "Recording 2026-07-31 at 00.00.00",
            ),
            (
                DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 59, second: 59),
                "Recording 2026-12-31 at 23.59.59",
            ),
        ]
    )
    func recordingBaseName(wallClock: DateComponents, expected: String) throws {
        let stockholm = try #require(TimeZone(identifier: "Europe/Stockholm"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = stockholm
        let date = try #require(calendar.date(from: wallClock))

        let name = FileNaming.recordingBaseName(at: date, timeZone: stockholm)

        #expect(name == expected)
        // Plain ASCII, whatever the user's language, region, calendar or digits are set to.
        #expect(name.allSatisfy { $0.isASCII })
    }

    /// The same moment reads differently on each wall clock: the name is in the time zone given.
    @Test(
        arguments: [
            ("Europe/Stockholm", "Recording 2026-12-08 at 14.32.10"),
            ("UTC", "Recording 2026-12-08 at 13.32.10"),
            ("Asia/Tokyo", "Recording 2026-12-08 at 22.32.10"),
            ("Asia/Kolkata", "Recording 2026-12-08 at 19.02.10"),
            ("America/Los_Angeles", "Recording 2026-12-08 at 05.32.10"),
            ("Pacific/Auckland", "Recording 2026-12-09 at 02.32.10"),
        ]
    )
    func recordingBaseNameUsesTheTimeZoneGiven(identifier: String, expected: String) throws {
        // 2026-12-08 13:32:10 UTC.
        let moment = Date(timeIntervalSince1970: 1_796_736_730)
        let timeZone = try #require(TimeZone(identifier: identifier))

        #expect(FileNaming.recordingBaseName(at: moment, timeZone: timeZone) == expected)
    }
}
