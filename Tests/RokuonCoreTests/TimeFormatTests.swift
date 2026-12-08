import Foundation
import RokuonCore
import Testing

struct TimeFormatTests {
    @Test(
        arguments: [
            (0.0, "0:00"),
            (19.4, "0:19"),
            (59.9, "0:59"),
            (60.0, "1:00"),
            (725.0, "12:05"),
            (3723.0, "1:02:03"),
            (36_000.0, "10:00:00"),
            (-5.0, "0:00"),
            (Double.nan, "0:00"),
            (Double.infinity, "0:00"),
            (-Double.infinity, "0:00"),
        ]
    )
    func clock(seconds: TimeInterval, expected: String) {
        #expect(TimeFormat.clock(seconds) == expected)
    }

    @Test(
        arguments: [
            (8.2, "-0:08"),
            (0.0, "-0:00"),
            (3723.9, "-1:02:03"),
            (-5.0, "-0:00"),
            (Double.nan, "-0:00"),
        ]
    )
    func remaining(seconds: TimeInterval, expected: String) {
        #expect(TimeFormat.remaining(seconds) == expected)
    }

    @Test(
        arguments: [
            (0.0, "0:00.0"),
            (12.44, "0:12.4"),
            (75.95, "1:15.9"),
            (59.99, "0:59.9"),
            (3723.45, "1:02:03.4"),
            (-0.5, "0:00.0"),
            (Double.nan, "0:00.0"),
            (Double.infinity, "0:00.0"),
        ]
    )
    func clockTenths(seconds: TimeInterval, expected: String) {
        #expect(TimeFormat.clockTenths(seconds) == expected)
    }

    @Test(
        arguments: [
            (0.0, "0 sec"),
            (50.0, "50 sec"),
            (59.9, "59 sec"),
            (60.0, "1 min"),
            (200.0, "3 min"),
            (3599.0, "59 min"),
            (3600.0, "1 hr"),
            (3659.0, "1 hr"),
            (3900.0, "1 hr 5 min"),
            (7260.0, "2 hr 1 min"),
            (-1.0, "0 sec"),
            (Double.nan, "0 sec"),
            (Double.infinity, "0 sec"),
        ]
    )
    func summary(seconds: TimeInterval, expected: String) {
        #expect(TimeFormat.summary(seconds) == expected)
    }

    /// Absurd durations still format; they must never trap in a number conversion.
    @Test func hugeValuesDoNotTrap() {
        let huge = Double.greatestFiniteMagnitude
        #expect(!TimeFormat.clock(huge).isEmpty)
        #expect(!TimeFormat.remaining(huge).isEmpty)
        #expect(!TimeFormat.clockTenths(huge).isEmpty)
        #expect(!TimeFormat.summary(huge).isEmpty)
    }
}
