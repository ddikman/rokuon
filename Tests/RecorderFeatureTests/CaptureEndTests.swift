import AVFoundation
import Foundation
import Testing

@testable import RecorderFeature

/// What the file output's last word means for the person. The errors are built the way AVFoundation delivers them: an
/// `NSError` in its own domain, with a flag saying whether the file was closed properly.
struct CaptureEndTests {
    private static func error(_ code: AVError.Code, fileWasSaved: Bool?) -> NSError {
        var info: [String: Any] = [:]
        if let fileWasSaved {
            info[AVErrorRecordingSuccessfullyFinishedKey] = NSNumber(value: fileWasSaved)
        }
        return NSError(domain: AVError.errorDomain, code: code.rawValue, userInfo: info)
    }

    @Test func noErrorMeansTheRecordingEndedAsAsked() {
        #expect(CaptureEnd.problem(from: nil) == nil)
    }

    /// The microphone or the session went away: what was recorded is kept, and the person is told it stopped.
    @Test(
        arguments: [
            AVError.Code.deviceWasDisconnected,
            .deviceNotConnected,
            .deviceInUseByAnotherApplication,
            .deviceAlreadyUsedByAnotherSession,
            .sessionNotRunning,
            .sessionConfigurationChanged,
            .deviceLockedForConfigurationByAnotherProcess,
        ]
    )
    func aMicrophoneProblemIsAnInterruption(code: AVError.Code) {
        #expect(CaptureEnd.problem(from: Self.error(code, fileWasSaved: true)) == .interrupted)
    }

    /// The file could not be written as it should have been.
    @Test(
        arguments: [
            AVError.Code.diskFull,
            .maximumFileSizeReached,
            .maximumNumberOfSamplesForFileFormatReached,
            .fileAlreadyExists,
            .noDataCaptured,
            .outOfMemory,
        ]
    )
    func aFileProblemIsCouldNotSave(code: AVError.Code) {
        #expect(CaptureEnd.problem(from: Self.error(code, fileWasSaved: true)) == .couldNotSave)
    }

    /// The code says what happened, so the flag does not change the answer for a code that is known.
    @Test func aKnownCodeIsDecidedByTheCodeAlone() {
        #expect(CaptureEnd.problem(from: Self.error(.diskFull, fileWasSaved: false)) == .couldNotSave)
        #expect(CaptureEnd.problem(from: Self.error(.deviceWasDisconnected, fileWasSaved: false)) == .interrupted)
        #expect(CaptureEnd.problem(from: Self.error(.deviceWasDisconnected, fileWasSaved: nil)) == .interrupted)
    }

    /// For anything else the flag decides: a file that was closed properly was only cut short.
    @Test func anUnknownErrorWithASavedFileIsAnInterruption() {
        #expect(CaptureEnd.problem(from: Self.error(.unknown, fileWasSaved: true)) == .interrupted)
    }

    @Test func anUnknownErrorWithoutASavedFileIsCouldNotSave() {
        #expect(CaptureEnd.problem(from: Self.error(.unknown, fileWasSaved: false)) == .couldNotSave)
    }

    @Test func anUnknownErrorWithoutTheFlagIsCouldNotSave() {
        #expect(CaptureEnd.problem(from: Self.error(.unknown, fileWasSaved: nil)) == .couldNotSave)
    }

    /// Another framework's error, such as the file layer's, is read by the flag in the same way.
    @Test func anErrorFromAnotherDomainIsDecidedByTheFlag() {
        let outOfSpace = CocoaError(.fileWriteOutOfSpace)
        #expect(CaptureEnd.problem(from: outOfSpace) == .couldNotSave)

        let cut = NSError(
            domain: "SomewhereElse",
            code: 1,
            userInfo: [AVErrorRecordingSuccessfullyFinishedKey: true],
        )
        #expect(CaptureEnd.problem(from: cut) == .interrupted)
    }

    /// The flag may arrive as a Swift `Bool` or as the `NSNumber` AVFoundation uses.
    @Test func theFlagIsReadAsABoolToo() {
        let cut = NSError(
            domain: AVError.errorDomain,
            code: AVError.Code.unknown.rawValue,
            userInfo: [AVErrorRecordingSuccessfullyFinishedKey: true],
        )
        #expect(CaptureEnd.problem(from: cut) == .interrupted)
    }
}
