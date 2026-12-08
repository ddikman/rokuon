import AppKit
import Testing

@testable import DesignSystem

struct FontsTests {
    @Test func registersPoppins() {
        Fonts.registerIfNeeded()
        Fonts.registerIfNeeded()
        for name in ["Poppins-Regular", "Poppins-Medium", "Poppins-SemiBold"] {
            #expect(NSFont(name: name, size: 12) != nil, "\(name) should be registered for this process")
        }
    }
}
