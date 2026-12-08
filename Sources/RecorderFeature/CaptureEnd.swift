import AVFoundation

/// What the file output's last report means for the person.
nonisolated enum CaptureEnd {
    /// The problem to tell the person about when the file output finishes with `error`, and `nil` when it finishes
    /// without one.
    ///
    /// AVFoundation gives an error whenever recording ends for a reason other than the call to stop, and then says
    /// in the error whether the file was closed properly anyway. A code that is known decides: the microphone or the
    /// session went away, which is an interruption, or the file could not be written, which is not. For any other
    /// error a file that was closed properly was only cut short.
    static func problem(from error: (any Error)?) -> RecordingError? {
        guard let error else { return nil }
        let nsError = error as NSError
        if nsError.domain == AVError.errorDomain, let code = AVError.Code(rawValue: nsError.code) {
            switch code {
            case .deviceWasDisconnected, .deviceNotConnected, .deviceInUseByAnotherApplication,
                .deviceAlreadyUsedByAnotherSession, .sessionNotRunning, .sessionConfigurationChanged,
                .deviceLockedForConfigurationByAnotherProcess:
                return .interrupted
            case .diskFull, .maximumFileSizeReached, .maximumNumberOfSamplesForFileFormatReached, .fileAlreadyExists,
                .noDataCaptured, .outOfMemory:
                return .couldNotSave
            default:
                break
            }
        }
        return fileWasSaved(in: nsError) ? .interrupted : .couldNotSave
    }

    /// The flag AVFoundation puts in the error: an `NSNumber`, or a `Bool` when the error was made in Swift.
    private static func fileWasSaved(in error: NSError) -> Bool {
        let flag = error.userInfo[AVErrorRecordingSuccessfullyFinishedKey]
        if let number = flag as? NSNumber {
            return number.boolValue
        }
        return (flag as? Bool) ?? false
    }
}
