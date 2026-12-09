import Testing

@testable import AppFeature

/// Which app opens a format is asked of LaunchServices, and no test asks it: the answer is the person's real settings.
/// What is made of the answer is tested, because it is the spec's rule that any copy of Rokuon counts as Rokuon: apps
/// are told apart by bundle identifier, and a missing identifier on either side never matches.
struct WorkspaceDefaultAppRegistryTests {
    @Test(
        arguments: [
            (defaultApp: "se.greycastle.rokuon", rokuon: "se.greycastle.rokuon", expected: true),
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
