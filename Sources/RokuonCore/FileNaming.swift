import Foundation

/// Names for files the app creates. It never picks a name that is taken, so it never overwrites a user's file.
public enum FileNaming {
    /// `url` if nothing is there, otherwise the first free name with ` 2`, ` 3`, ... added before the extension:
    /// `a.wav`, `a 2.wav`, `a 3.wav`. Nothing is created: the name is only free until someone takes it.
    public static func uniqueURL(for url: URL, fileManager: FileManager = .default) -> URL {
        guard fileManager.fileExists(atPath: url.path) else {
            return url
        }

        let folder = url.deletingLastPathComponent()
        let baseName = url.deletingPathExtension().lastPathComponent
        let fileExtension = url.pathExtension
        var number = 2
        while true {
            let name = "\(baseName) \(number)"
            let candidate = folder.appendingPathComponent(fileExtension.isEmpty ? name : "\(name).\(fileExtension)")
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
            number += 1
        }
    }

    /// The name, without extension, of a new recording: `Recording 2026-12-08 at 14.32.10`, the wall clock in
    /// `timeZone`. Dots stand in for colons, which Finder shows as slashes. The result is the same whatever
    /// language, region or calendar the user has chosen.
    public static func recordingBaseName(at date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.dateFormat = "'Recording' yyyy-MM-dd 'at' HH.mm.ss"
        return formatter.string(from: date)
    }
}
