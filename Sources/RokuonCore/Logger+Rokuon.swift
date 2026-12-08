import Foundation
import os

extension Logger {
    /// The app's logger for one part of the code: subsystem `se.greycastle.rokuon`, with the module's name as the
    /// category, for example `Logger.rokuon("LibraryFeature")`. Diagnostics go here, never to `print`.
    public static func rokuon(_ category: String) -> Logger {
        Logger(subsystem: "se.greycastle.rokuon", category: category)
    }
}

extension Error {
    /// The error as it can go into the log with `privacy: .public`: its domain and its code, such as
    /// `NSCocoaErrorDomain 260`. For a Swift error they are its type and the number of its case.
    ///
    /// Log an error with this and never with its description. A plain interpolation, such as a file's name, is redacted
    /// by the logger, but the description of a file error holds the whole path (`NSFilePath`, `NSURL`), and a Swift
    /// error's holds what it carries, so making either public would put the person's file names and folders into the
    /// system log in clear text. The domain and the code hold nothing of theirs.
    public var logSummary: String {
        let error = self as NSError
        return "\(error.domain) \(error.code)"
    }
}
