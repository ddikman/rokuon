# 0004. XcodeGen project, committed

- Status: Accepted
- Date: 2026-12-08

## Context

The Xcode project holds only a thin app target, but hand-edited `.pbxproj` files are a merge hazard and hide their settings in a GUI. Contributors should still be able to clone the repository and open the project without installing extra tools.

## Decision

`App/project.yml` is the source of truth. XcodeGen generates `App/Rokuon.xcodeproj` and `App/Info.plist` from it, and both generated outputs are committed. Run `make project` after changing `project.yml` and commit the result; never edit the generated files by hand. Signing lives in `App/Config/Base.xcconfig` (ad-hoc by default) and an optional git-ignored `Local.xcconfig`, never in the `settings:` block of `project.yml`, where it would override the xcconfig.

## Consequences

- A clone builds with Xcode alone (`make app`, or open the project). XcodeGen is needed only to change `project.yml` (`brew install xcodegen`).
- Project changes are reviewed as `project.yml` diffs, with the generated files alongside.
- The committed project can drift if someone edits it in Xcode. Right after a commit, `make project && git status --short App` must show nothing. CI does not check this yet.
- That check holds only in a checkout folder named `rokuon`. The generated `project.pbxproj` records the folder's name in two lines, the package's file reference (`name = rokuon`) and its entry in the `Packages` group, so in a differently named folder `make project` rewrites exactly those two lines; leave them as `rokuon` when you commit. No XcodeGen setting avoids this: `excludeFromProject: true` drops the package reference, and the build then fails with "Missing package product 'AppFeature'".
- Generation is deterministic for a given XcodeGen version and folder name, and the project holds no absolute paths: the package is referenced as `..`. The committed files were generated with XcodeGen 2.49.0.
