import Testing

@testable import AppFeature

/// What macOS says about the app that opens a format is asked of LaunchServices, and no test asks: the answer is the
/// person's real settings. What is made of the answer is tested, because it is the spec's "any copy of Rokuon counts as
/// Rokuon": apps are told apart by bundle identifier, and an app or a Rokuon without one is never a match.
struct WorkspaceDefaultAppRegistryTests {
    @Test(
        arguments: [
            (defaultApp: "se.greycastle.rokuon" as String?, rokuon: "se.greycastle.rokuon" as String?, expected: true),
            (defaultApp: "com.apple.Music", rokuon: "se.greycastle.rokuon", expected: false),
            (defaultApp: nil, rokuon: "se.greycastle.rokuon", expected: false),
            (defaultApp: "se.greycastle.rokuon", rokuon: nil, expected: false),
            (defaultApp: nil, rokuon: nil, expected: false),
        ]
    )
    func anAppIsRokuonOnlyWhenBothHaveTheSameBundleIdentifier(defaultApp: String?, rokuon: String?, expected: Bool) {
        let result = WorkspaceDefaultAppRegistry.isRokuon(defaultAppIdentifier: defaultApp, rokuonIdentifier: rokuon)

        #expect(result == expected)
    }
}
