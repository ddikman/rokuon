import os

extension Logger {
    /// The app's logger for one part of the code: subsystem `se.greycastle.rokuon`, with the module's name as the
    /// category, for example `Logger.rokuon("LibraryFeature")`. Diagnostics go here, never to `print`.
    public static func rokuon(_ category: String) -> Logger {
        Logger(subsystem: "se.greycastle.rokuon", category: category)
    }
}
