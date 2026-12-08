import AppKit
import CoreText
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

    /// `NSFont(name:)` also finds a Poppins that is installed on the machine, so the test above can pass with the
    /// bundled files never registered. This one asks which font files this process can use, and wants the bundle's.
    @Test func theFilesFromTheBundleAreWhatWasRegistered() {
        Fonts.registerIfNeeded()
        let usable = Set(
            (CTFontManagerCopyAvailableFontURLs() as? [URL] ?? []).map { $0.resolvingSymlinksInPath().path }
        )
        for weight in PoppinsWeight.allCases {
            guard let file = Fonts.bundledURL(for: weight) else {
                Issue.record("\(weight.rawValue).ttf is not in the bundle")
                continue
            }
            #expect(
                usable.contains(file.resolvingSymlinksInPath().path),
                "\(weight.rawValue) should be registered from the bundle",
            )
        }
    }
}
