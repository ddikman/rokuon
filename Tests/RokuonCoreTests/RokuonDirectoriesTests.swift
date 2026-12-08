import Foundation
import RokuonCore
import RokuonTestSupport
import Testing

/// Only `ensureDirectory`, and only inside a temporary directory. `recordings()`, `converted()` and
/// `applicationSupport()` create folders in the user's Music and Library, which no test may touch.
struct RokuonDirectoriesTests {
    @Test func ensureDirectoryCreatesNestedFolders() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let nested = directory.url.appendingPathComponent("one/two/three", isDirectory: true)

        let created = try RokuonDirectories.ensureDirectory(nested)

        #expect(created == nested)
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: nested.path, isDirectory: &isDirectory))
        #expect(isDirectory.boolValue)
    }

    @Test func ensureDirectoryIsIdempotent() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let folder = directory.url.appendingPathComponent("Rokuon", isDirectory: true)
        let first = try RokuonDirectories.ensureDirectory(folder)
        let file = first.appendingPathComponent("keep.txt")
        try Data("keep me".utf8).write(to: file)

        let second = try RokuonDirectories.ensureDirectory(folder)

        #expect(second == first)
        #expect(try Data(contentsOf: file) == Data("keep me".utf8))
    }

    /// A file where the folder should go is the user's, so it is an error and the file stays as it was.
    @Test func ensureDirectoryNeverReplacesAFile() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = directory.url.appendingPathComponent("Rokuon")
        try Data("not a folder".utf8).write(to: file)

        #expect(throws: (any Error).self) {
            try RokuonDirectories.ensureDirectory(file)
        }
        #expect(try Data(contentsOf: file) == Data("not a folder".utf8))
    }
}
