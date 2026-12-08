import Foundation
import RokuonCore
import RokuonTestSupport
import Testing

/// An error that carries a file name, as the app's own typed errors do.
enum ErrorWithAFileName: Error {
    case missing(String)
    case unreadable(name: String, reason: String)
}

/// What an error may say when it goes into the system log with `privacy: .public`: the logger redacts a plain
/// interpolation, such as a file's name, and a public description of a file error would put the whole path back in.
struct ErrorLogSummaryTests {
    @Test func aFileErrorFromTheSystemIsReducedToItsDomainAndCode() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let missing = directory.url.appendingPathComponent("Private Song Title.wav")
        var caught: (any Error)?
        do {
            _ = try Data(contentsOf: missing)
        } catch {
            caught = error
        }
        let error = try #require(caught)

        let summary = error.logSummary

        #expect(summary == "NSCocoaErrorDomain 260")
        #expect(!summary.contains("Private Song Title"))
        #expect(!summary.contains(directory.url.lastPathComponent), "the folder is not in it either")
    }

    /// The user info of a Cocoa file error holds the path and the URL, and an error beneath it can hold them again.
    @Test func thePathsInAnErrorsUserInfoAreLeftOut() {
        let path = "/Users/someone/Music/Private Song Title.wav"
        let underlying = NSError(
            domain: NSPOSIXErrorDomain,
            code: 2,
            userInfo: [NSFilePathErrorKey: path],
        )
        let error = NSError(
            domain: NSCocoaErrorDomain,
            code: CocoaError.fileReadNoSuchFile.rawValue,
            userInfo: [
                NSFilePathErrorKey: path,
                NSURLErrorKey: URL(fileURLWithPath: path),
                NSUnderlyingErrorKey: underlying,
            ],
        )

        let summary = error.logSummary

        #expect(String(describing: error).contains("Private Song Title"), "what the description holds")
        #expect(summary == "NSCocoaErrorDomain 260")
        #expect(!summary.contains("Private Song Title"))
        #expect(!summary.contains("/Users/someone"))
        #expect(!summary.contains("Music"))
    }

    @Test func aNegativeCodeKeepsItsSign() {
        let error = NSError(domain: NSOSStatusErrorDomain, code: -10_867)

        #expect(error.logSummary == "NSOSStatusErrorDomain -10867")
    }

    /// A Swift error is its type and the number of its case: what it carries, a file name here, is left out.
    @Test func aSwiftErrorIsReducedToItsTypeAndTheNumberOfItsCase() {
        let missing = ErrorWithAFileName.missing("Private Song Title.wav")
        let unreadable = ErrorWithAFileName.unreadable(name: "Private Song Title.wav", reason: "not audio")

        #expect(String(describing: missing).contains("Private Song Title"), "what the description holds")
        #expect(missing.logSummary.contains("ErrorWithAFileName"))
        #expect(missing.logSummary.hasSuffix(" 0"))
        #expect(unreadable.logSummary.contains("ErrorWithAFileName"))
        #expect(unreadable.logSummary.hasSuffix(" 1"))
        #expect(!missing.logSummary.contains("Private Song Title"))
        #expect(!unreadable.logSummary.contains("Private Song Title"))
        #expect(!unreadable.logSummary.contains("not audio"))
    }

    /// An error with a message for the person, and a name inside it, gives the log nothing of either.
    @Test func theAppsOwnErrorsGiveNoNames() {
        let error = AudioFileError.unreadable("Private Song Title.wav")

        #expect(error.logSummary == "RokuonCore.AudioFileError 0")
        #expect(!error.logSummary.contains("Private Song Title"))
    }
}
