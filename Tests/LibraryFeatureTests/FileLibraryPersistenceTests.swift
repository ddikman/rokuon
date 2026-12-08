import Foundation
import LibraryFeature
import RokuonTestSupport
import Testing

struct FileLibraryPersistenceTests {
    /// A folder of its own for `library.json`, removed again when `body` ends.
    private func withLibraryFolder(_ body: (URL, FileLibraryPersistence) throws -> Void) throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = directory.url.appendingPathComponent("library.json")
        try body(directory.url, FileLibraryPersistence(fileURL: file))
    }

    private func text(of url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    private func names(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    @Test func roundTrip() throws {
        try withLibraryFolder { folder, persistence in
            let remembered = Track(
                url: URL(fileURLWithPath: "/Music/A song, 1.mp3"),
                bookmark: Data([1, 2, 3, 4, 5]),
                duration: 12.5,
                isMissing: true,
            )
            let plain = Track(url: URL(fileURLWithPath: "/Music/b.wav"))

            try persistence.save([remembered, plain])
            let loaded = try persistence.load()
            let json = try text(of: folder.appendingPathComponent("library.json"))

            #expect(loaded.map(\.id) == [remembered.id, plain.id])
            #expect(loaded.map(\.url) == [remembered.url, plain.url])
            #expect(loaded.map(\.bookmark) == [remembered.bookmark, nil])
            #expect(loaded.map(\.duration) == [12.5, nil])
            // Whether a file is missing is worked out again on every launch, so it is never written.
            #expect(loaded.map(\.isMissing) == [false, false])
            #expect(!json.contains("isMissing"))
        }
    }

    @Test func fileFormat() throws {
        try withLibraryFolder { folder, persistence in
            try persistence.save([Track(url: URL(fileURLWithPath: "/Music/a.wav"), duration: 3)])

            let data = try Data(contentsOf: folder.appendingPathComponent("library.json"))
            let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            let tracks = try #require(root["tracks"] as? [[String: Any]])

            #expect(root["version"] as? Int == 1)
            #expect(tracks.count == 1)
            #expect(tracks.first?["duration"] as? Double == 3)
        }
    }

    @Test func missingFileLoadsEmpty() throws {
        try withLibraryFolder { folder, persistence in
            let loaded = try persistence.load()
            let remaining = try names(in: folder)

            #expect(loaded.isEmpty)
            #expect(remaining.isEmpty)
        }
    }

    @Test func createsParentDirectory() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let folder = directory.url.appendingPathComponent("not/there/yet", isDirectory: true)
        let persistence = FileLibraryPersistence(fileURL: folder.appendingPathComponent("library.json"))

        try persistence.save([Track(url: URL(fileURLWithPath: "/Music/a.wav"))])
        let written = try names(in: folder)
        let loaded = try persistence.load()

        #expect(written == ["library.json"])
        #expect(loaded.count == 1)
    }

    @Test func corruptFileIsSetAsideAndLoadsEmpty() throws {
        try withLibraryFolder { folder, persistence in
            try Data("not json".utf8).write(to: folder.appendingPathComponent("library.json"))

            let loaded = try persistence.load()
            let setAside = try text(of: folder.appendingPathComponent("library.corrupt.json"))
            let remaining = try names(in: folder)

            #expect(loaded.isEmpty)
            #expect(setAside == "not json")
            #expect(remaining == ["library.corrupt.json"])
        }
    }

    /// A list saved by a newer version of the app is not one this version can read, and it must not be overwritten.
    @Test func unsupportedVersionIsSetAside() throws {
        try withLibraryFolder { folder, persistence in
            let newer = #"{"version": 2, "tracks": []}"#
            try Data(newer.utf8).write(to: folder.appendingPathComponent("library.json"))

            let loaded = try persistence.load()
            let setAside = try text(of: folder.appendingPathComponent("library.corrupt.json"))
            let remaining = try names(in: folder)

            #expect(loaded.isEmpty)
            #expect(setAside == newer)
            #expect(remaining == ["library.corrupt.json"])
        }
    }

    /// The copy set aside earlier can be the only copy of a good list (one a newer build wrote, say), so a later bad
    /// list is kept beside it under the next free name, and the first copy stays as it was.
    @Test func aSecondCorruptFileIsKeptBesideTheFirst() throws {
        try withLibraryFolder { folder, persistence in
            try Data("first".utf8).write(to: folder.appendingPathComponent("library.json"))
            _ = try persistence.load()
            try Data("second".utf8).write(to: folder.appendingPathComponent("library.json"))

            let loaded = try persistence.load()
            let first = try text(of: folder.appendingPathComponent("library.corrupt.json"))
            let second = try text(of: folder.appendingPathComponent("library.corrupt 2.json"))
            let remaining = try names(in: folder)

            #expect(loaded.isEmpty)
            #expect(first == "first")
            #expect(second == "second")
            #expect(remaining == ["library.corrupt 2.json", "library.corrupt.json"])
        }
    }

    @Test func aThirdCorruptFileIsKeptToo() throws {
        try withLibraryFolder { folder, persistence in
            for contents in ["first", "second", "third"] {
                try Data(contents.utf8).write(to: folder.appendingPathComponent("library.json"))
                _ = try persistence.load()
            }

            let first = try text(of: folder.appendingPathComponent("library.corrupt.json"))
            let second = try text(of: folder.appendingPathComponent("library.corrupt 2.json"))
            let third = try text(of: folder.appendingPathComponent("library.corrupt 3.json"))
            let remaining = try names(in: folder)

            #expect([first, second, third] == ["first", "second", "third"])
            #expect(remaining == ["library.corrupt 2.json", "library.corrupt 3.json", "library.corrupt.json"])
        }
    }

    /// A list from a newer build is set aside like any other, and a later bad list does not push it out.
    @Test func aListFromANewerVersionIsNotPushedOutByALaterBadOne() throws {
        try withLibraryFolder { folder, persistence in
            let newer = #"{"version": 2, "tracks": []}"#
            try Data(newer.utf8).write(to: folder.appendingPathComponent("library.json"))
            _ = try persistence.load()
            try Data("not json".utf8).write(to: folder.appendingPathComponent("library.json"))

            _ = try persistence.load()

            #expect(try text(of: folder.appendingPathComponent("library.corrupt.json")) == newer)
            #expect(try text(of: folder.appendingPathComponent("library.corrupt 2.json")) == "not json")
        }
    }

    @Test func saveIsAtomic() throws {
        try withLibraryFolder { folder, persistence in
            let first = Track(url: URL(fileURLWithPath: "/Music/a.wav"))
            let second = Track(url: URL(fileURLWithPath: "/Music/b.wav"))
            let third = Track(url: URL(fileURLWithPath: "/Music/c.wav"))

            try persistence.save([first])
            try persistence.save([second, third])
            let remaining = try names(in: folder)
            let loaded = try persistence.load()

            #expect(remaining == ["library.json"])
            #expect(loaded.map(\.displayName) == ["b.wav", "c.wav"])
        }
    }
}
