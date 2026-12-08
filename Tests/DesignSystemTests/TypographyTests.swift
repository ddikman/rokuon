import SwiftUI
import Testing

@testable import DesignSystem

struct TypographyTests {
    private typealias Row = (
        style: RokuonTextStyle, size: CGFloat, face: RokuonTextStyle.Face, tracking: CGFloat, isUppercase: Bool
    )

    /// The type scale of spec 4.1, one row per style, so a change to a size or a weight has to change this table too.
    @Test func scaleMatchesSpec() {
        let spec: [Row] = [
            (.display, 22, .poppins(.semibold), 0, false),
            (.title, 16, .poppins(.semibold), 0, false),
            (.body, 13, .poppins(.regular), 0, false),
            (.bodyStrong, 13, .poppins(.medium), 0, false),
            (.caption, 11, .poppins(.regular), 0, false),
            (.label, 10, .poppins(.semibold), 1.2, true),
            (.mono, 12, .monospaced, 0, false),
            (.monoLarge, 28, .monospaced, 0, false),
        ]
        // The set sees a style with no row, and the count sees a row that is there twice: only the two together say
        // that every style has a row, and only once.
        #expect(Set(spec.map(\.style)) == Set(RokuonTextStyle.allCases), "every style has a row")
        #expect(spec.count == RokuonTextStyle.allCases.count, "no style has two rows")
        for row in spec {
            #expect(row.style.size == row.size, "\(row.style) size")
            #expect(row.style.face == row.face, "\(row.style) face")
            #expect(row.style.tracking == row.tracking, "\(row.style) tracking")
            #expect(row.style.isUppercase == row.isUppercase, "\(row.style) capitalisation")
        }
    }
}
