import Foundation

/// How times are written in the list, the now-playing header, the recorder and the footer.
///
/// Times are floored, never rounded up, so a clock never shows a moment that has not been reached. A negative or
/// non-finite time counts as zero.
public enum TimeFormat {
    /// A clock reading in whole seconds: `0:19`, `12:05`, `1:02:03`.
    public static func clock(_ seconds: TimeInterval) -> String {
        clockText(wholeSeconds: flooredUnits(of: seconds, perSecond: 1))
    }

    /// Time left, as a clock reading with a minus sign: `-0:08`.
    public static func remaining(_ seconds: TimeInterval) -> String {
        "-" + clock(seconds)
    }

    /// A clock reading with tenths of a second: `0:12.4`.
    public static func clockTenths(_ seconds: TimeInterval) -> String {
        let tenths = flooredUnits(of: seconds, perSecond: 10)
        return "\(clockText(wholeSeconds: tenths / 10)).\(tenths % 10)"
    }

    /// A total length in words, for the list footer: `50 sec`, `3 min`, `1 hr`, `1 hr 5 min`. Seconds are left
    /// out once there is a minute, minutes once there are only whole hours.
    public static func summary(_ seconds: TimeInterval) -> String {
        let total = flooredUnits(of: seconds, perSecond: 1)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 {
            return minutes > 0 ? "\(hours) hr \(minutes) min" : "\(hours) hr"
        }
        if minutes > 0 {
            return "\(minutes) min"
        }
        return "\(total) sec"
    }

    /// Longest time that is formatted as given (about 31,700 years). Anything longer is cut to it, so converting a
    /// wild value to `Int` can never trap.
    private static let maximumSeconds = 1e12

    /// `seconds` as a whole number of units, each `1 / perSecond` of a second, rounded down.
    private static func flooredUnits(of seconds: TimeInterval, perSecond: Double) -> Int {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return Int((min(seconds, maximumSeconds) * perSecond).rounded(.down))
    }

    private static func clockText(wholeSeconds total: Int) -> String {
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return "\(hours):\(twoDigits(minutes)):\(twoDigits(seconds))"
        }
        return "\(minutes):\(twoDigits(seconds))"
    }

    private static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }
}
