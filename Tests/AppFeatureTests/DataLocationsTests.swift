import Foundation
import RokuonTestSupport
import Testing

@testable import AppFeature

/// Where the live app keeps its files is chosen from the environment alone, and choosing makes nothing. The smoke test
/// of the running app rests on this: with `ROKUON_DATA_DIR` set, nothing is written to the person's own folders.
struct DataLocationsTests {
    /// The three paths of a `.folder` choice, in the order library, recordings, converted; `nil` for `.standard`.
    private func paths(_ locations: DataLocations) -> [String]? {
        guard case .folder(let library, let recordings, let converted) = locations else { return nil }
        return [library.path, recordings.path, converted.path]
    }

    @Test func withoutTheVariableTheAppUsesTheStandardFolders() {
        #expect(DataLocations(environment: [:]) == .standard)
    }

    @Test func otherVariablesChangeNothing() {
        #expect(DataLocations(environment: ["HOME": "/Users/someone", "PATH": "/usr/bin"]) == .standard)
    }

    @Test func anEmptyVariableMeansTheStandardFolders() {
        #expect(DataLocations(environment: ["ROKUON_DATA_DIR": ""]) == .standard)
    }

    @Test func aBlankVariableMeansTheStandardFolders() {
        #expect(DataLocations(environment: ["ROKUON_DATA_DIR": "  \n"]) == .standard)
    }

    @Test func withTheVariableEverythingLivesUnderItsFolder() {
        let locations = DataLocations(environment: ["ROKUON_DATA_DIR": "/tmp/rokuon-smoke/data"])

        #expect(
            paths(locations) == [
                "/tmp/rokuon-smoke/data/library.json",
                "/tmp/rokuon-smoke/data/Recordings",
                "/tmp/rokuon-smoke/data/Converted",
            ]
        )
    }

    @Test func aTrailingSlashChangesNothing() {
        let plain = DataLocations(environment: ["ROKUON_DATA_DIR": "/tmp/rokuon-smoke/data"])
        let slash = DataLocations(environment: ["ROKUON_DATA_DIR": "/tmp/rokuon-smoke/data/"])

        #expect(paths(slash) == paths(plain))
        #expect(paths(slash) != nil)
    }

    @Test func choosingCreatesNothingOnDisk() throws {
        let scratch = try TemporaryDirectory()
        defer { scratch.remove() }
        let data = scratch.url.appendingPathComponent("data", isDirectory: true)

        let locations = DataLocations(environment: ["ROKUON_DATA_DIR": data.path])

        #expect(locations != .standard)
        #expect(!FileManager.default.fileExists(atPath: data.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.url.path).isEmpty)
    }
}
