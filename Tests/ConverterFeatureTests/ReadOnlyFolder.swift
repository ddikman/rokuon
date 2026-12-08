import Foundation

/// A folder that cannot be written to, for the tests of what happens when a source lives in one. It holds the files
/// named in `containing`, which are made before the folder is locked.
///
/// Call `restore()` in a `defer`, so the temporary directory around the folder can be removed again:
///
///     let locked = try ReadOnlyFolder(named: "locked", in: directory.url)
///     defer { locked.restore() }
struct ReadOnlyFolder {
    let url: URL

    init(named name: String, in directory: URL, containing fileNames: [String] = ["a.mp3"]) throws {
        url = directory.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        for fileName in fileNames {
            try Data("placeholder".utf8).write(to: url.appendingPathComponent(fileName))
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: url.path)
    }

    /// Gives the right to write back, so the folder can be removed.
    func restore() {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    func file(_ name: String) -> URL {
        url.appendingPathComponent(name)
    }
}
