// swift-tools-version: 6.2
import PackageDescription

// Swift 6 language mode is already the default for tools-version 6.x; `swiftLanguageModes` below just states it.
//
// Both features below are "enabled in Swift 7" on Swift 6.4, i.e. they are NOT on by default in Swift 6 mode:
// - NonisolatedNonsendingByDefault (SE-0461): `nonisolated async` functions run on the caller's actor instead of
//   hopping to the global executor. Mark CPU-heavy work (audio conversion, decoding) `@concurrent` to opt back out.
// - InferIsolatedConformances (SE-0470): `@MainActor` types may conform to protocols (Comparable, Hashable, ...) with
//   main-actor witnesses without writing `extension T: @MainActor P`.
// `RokuonCore`, `RokuonTestSupport` and `RokuonCoreTests` use `commonSwiftSettings` alone.
let commonSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

// UI targets and their test targets additionally treat every declaration as @MainActor unless it opts out with
// `nonisolated`. Test targets need it too, otherwise an unannotated @Test cannot call main-actor code.
let uiSwiftSettings: [SwiftSetting] =
    commonSwiftSettings + [
        .defaultIsolation(MainActor.self)
    ]

// The dependency lists below ARE the module rule (see AGENTS.md and docs/adr/0002). Changing one needs an ADR.
let package = Package(
    name: "Rokuon",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "AppFeature", targets: ["AppFeature"]),
        .executable(name: "PreviewRenderer", targets: ["PreviewRenderer"]),
    ],
    targets: [
        // Shared kernel and test helpers. RokuonCore depends on nothing.
        .target(
            name: "RokuonCore",
            swiftSettings: commonSwiftSettings,
        ),
        .target(
            name: "RokuonTestSupport",
            dependencies: ["RokuonCore"],
            // `.copy` keeps the committed fixtures byte for byte and in their folder: look them up in "Resources".
            resources: [.copy("Resources")],
            swiftSettings: commonSwiftSettings,
        ),

        // Tokens, fonts and reusable controls. Depends on nothing.
        .target(
            name: "DesignSystem",
            // `.copy` keeps the folder, so the fonts are looked up with `subdirectory: "Fonts"`. `.process` would flatten
            // it and fail with "multiple resources named 'OFL.txt'" as soon as a second font family ships its licence.
            resources: [.copy("Resources/Fonts")],
            swiftSettings: uiSwiftSettings,
        ),

        // Features depend only on RokuonCore and DesignSystem, never on each other.
        .target(
            name: "LibraryFeature",
            dependencies: ["RokuonCore", "DesignSystem"],
            swiftSettings: uiSwiftSettings,
        ),
        .target(
            name: "PlayerFeature",
            dependencies: ["RokuonCore", "DesignSystem"],
            swiftSettings: uiSwiftSettings,
        ),
        .target(
            name: "ConverterFeature",
            dependencies: ["RokuonCore", "DesignSystem"],
            swiftSettings: uiSwiftSettings,
        ),
        .target(
            name: "RecorderFeature",
            dependencies: ["RokuonCore", "DesignSystem"],
            swiftSettings: uiSwiftSettings,
        ),

        // The composition root: the only place the features meet.
        .target(
            name: "AppFeature",
            dependencies: [
                "RokuonCore",
                "DesignSystem",
                "LibraryFeature",
                "PlayerFeature",
                "ConverterFeature",
                "RecorderFeature",
            ],
            swiftSettings: uiSwiftSettings,
        ),

        // Dev tool: renders named UI scenes to PNG. Not part of the app.
        .executableTarget(
            name: "PreviewRenderer",
            dependencies: [
                "AppFeature",
                "DesignSystem",
                "RokuonCore",
                "LibraryFeature",
                "PlayerFeature",
                "ConverterFeature",
                "RecorderFeature",
            ],
            swiftSettings: uiSwiftSettings,
        ),

        // Tests.
        .testTarget(
            name: "RokuonCoreTests",
            dependencies: ["RokuonCore", "RokuonTestSupport"],
            swiftSettings: commonSwiftSettings,
        ),
        .testTarget(
            name: "DesignSystemTests",
            dependencies: ["DesignSystem"],
            swiftSettings: uiSwiftSettings,
        ),
        .testTarget(
            name: "LibraryFeatureTests",
            dependencies: ["LibraryFeature", "RokuonCore", "RokuonTestSupport"],
            swiftSettings: uiSwiftSettings,
        ),
        .testTarget(
            name: "PlayerFeatureTests",
            dependencies: ["PlayerFeature", "RokuonCore", "RokuonTestSupport"],
            swiftSettings: uiSwiftSettings,
        ),
        .testTarget(
            name: "ConverterFeatureTests",
            dependencies: ["ConverterFeature", "RokuonCore", "RokuonTestSupport"],
            swiftSettings: uiSwiftSettings,
        ),
        .testTarget(
            name: "RecorderFeatureTests",
            dependencies: ["RecorderFeature", "RokuonCore", "RokuonTestSupport"],
            swiftSettings: uiSwiftSettings,
        ),
        // AppFeatureTests builds the features' public fakes directly, so it sees all four features.
        .testTarget(
            name: "AppFeatureTests",
            dependencies: [
                "AppFeature",
                "LibraryFeature",
                "PlayerFeature",
                "ConverterFeature",
                "RecorderFeature",
                "RokuonCore",
                "RokuonTestSupport",
            ],
            swiftSettings: uiSwiftSettings,
        ),
    ],
    swiftLanguageModes: [.v6],
)
