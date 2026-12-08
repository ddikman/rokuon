# 0002. Feature modules as package targets

- Status: Accepted
- Date: 2026-12-08

## Context

Rokuon should be easy for contributors and coding agents to work in. The rule "features never import each other" keeps slices independent, but a convention erodes unless something enforces it, and a fast build-and-test loop matters more than anything else for agents. Three structures were considered: feature modules in a Swift package with a thin Xcode app target; one Xcode app target with feature folders (simpler, but boundaries are only convention and tests need `xcodebuild`); and a cross-platform shell around ffmpeg (neither small nor native, and it needs the bundling that [0001](0001-native-frameworks-only.md) rules out).

## Decision

`RokuonCore`, `DesignSystem`, the four feature modules and `AppFeature` are targets of one Swift package at the repository root. The dependency lists in `Package.swift` are the module rule: `RokuonCore` and `DesignSystem` depend on nothing, features depend only on those two and never on each other, and `AppFeature` depends on all of them. The Xcode project holds only the entry point, Info.plist, entitlements and assets.

## Consequences

- The compiler enforces the boundaries: a feature that imports another feature does not build.
- `swift build`, `swift test` and `swift format` work without Xcode; only the app bundle needs `xcodebuild`.
- Behaviour that spans features is written in `AppFeature`, with `URL`s and closures between the features. Public APIs and public fakes are some boilerplate, and the price of the boundary.
- Changing a target's dependencies is a design decision and needs a new ADR.
