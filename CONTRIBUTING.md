# Contributing

Thanks for helping with Rokuon. Coding agents read [AGENTS.md](AGENTS.md); it holds the project rules in full and is short enough for people too. This file covers getting set up and what a good pull request looks like.

## Prerequisites

- macOS 15 or later (developed on macOS 26).
- Xcode with Swift 6.2 or later (developed with Xcode 27.2 and Swift 6.4). `swift format` ships with it.
- `brew install xcodegen`, only when you change `App/project.yml`.

## First build

```sh
make build    # swift build: every package target
make test     # swift test
make app      # the Debug app, into build/DerivedData/Build/Products/Debug/Rokuon.app
make run      # build the app and open it
```

`make` on its own lists every command. The Xcode project is committed, so you can also open `App/Rokuon.xcodeproj` to run or debug the app, or open `Package.swift` for package-only work.

`make app` prints one line from Xcode that contains `warning: Metadata extraction skipped`. It is harmless and cannot be switched off from the project. Local builds are ad-hoc signed, so macOS may ask for microphone access again after a rebuild.

## Trying the app without touching your own files

`make run` opens the app on your own list and your own `~/Music/Rokuon` folder. To try it on a scratch folder instead, set `ROKUON_DATA_DIR` to an absolute path when you launch the app:

```sh
open --env ROKUON_DATA_DIR=/tmp/rokuon-data build/DerivedData/Build/Products/Debug/Rokuon.app
```

The list is then `/tmp/rokuon-data/library.json`, recordings go to `/tmp/rokuon-data/Recordings`, and a conversion that cannot save beside its source goes to `/tmp/rokuon-data/Converted`. The folders are made when the app first writes to them. Without the variable the app uses `~/Library/Application Support/Rokuon` and `~/Music/Rokuon`. The window's size and the recording options are kept in the app's normal preferences either way.

The offer to make Rokuon the default app for a format ignores the scratch folder: with `ROKUON_DATA_DIR` set it still uses your real preferences and your real default app settings. Its answers are kept in the normal preferences, so they also stop the offer in an installed copy. **Switch default** makes the copy you are running the real default app for that format, and that copy may be a Debug build in `build/DerivedData`. To get the offers back, quit Rokuon and delete the answers:

```sh
defaults delete se.greycastle.rokuon defaultApp.answeredTypes
```

## Workflow

1. Read the part of the [design spec](docs/superpowers/specs/2026-12-08-rokuon-v1-design.md) you are changing, and [docs/architecture.md](docs/architecture.md) if you add a module or wire features together.
2. Write the test first and watch it fail, then make it pass. Tests use Swift Testing.
3. For a UI change, run `make previews` and look at the PNGs in `.build/previews/` before you open a pull request.
4. Before committing, run `make lint && make build && make test`, plus `make app` if you touched `App/`, `Package.swift` or `AppFeature`. `make format` fixes formatting for you.
5. Commit with [Conventional Commits](https://www.conventionalcommits.org) (`feat(library): ...`, `fix(player): ...`, `docs: ...`), small and focused.

## Tests

Tests never touch the microphone, the network, `~/Music` or `~/Library`, never play sound, and clean up their temporary directories. One test records a second from the real default microphone. It is opt-in and not part of the normal run or of CI:

```sh
ROKUON_MIC_TESTS=1 swift test
```

macOS asks your terminal for microphone access the first time.

To run one suite or one test, name it: `swift test --filter LibraryStoreTests`.

## Logs

The app writes to the unified log under the subsystem `se.greycastle.rokuon`, with one category per module. To follow it while the app runs:

```sh
log stream --level debug --predicate 'subsystem == "se.greycastle.rokuon"'
```

## Changing the Xcode project

Edit `App/project.yml`, run `make project`, and commit the regenerated `App/Rokuon.xcodeproj` and `App/Info.plist` together with it. Never hand-edit the generated files. The committed files were generated with XcodeGen 2.49.0. Right after a commit, `make project && git status --short App` should print nothing, but only in a checkout folder named `rokuon`: `project.pbxproj` records the folder's name in two lines, so in a differently named folder `make project` rewrites exactly those two lines. Leave them as `rokuon` when you commit; no XcodeGen setting avoids this.

## Signing

Builds are ad-hoc signed by default (`App/Config/Base.xcconfig`). To sign with your own Apple Developer team, copy `App/Config/Local.xcconfig.example` to `App/Config/Local.xcconfig`, which is git-ignored, and fill in your team. The example signs with `Developer ID Application`, which needs `CODE_SIGN_STYLE = Manual`; for development builds use `CODE_SIGN_STYLE = Automatic` with `CODE_SIGN_IDENTITY = Apple Development` instead. The two settings must go together: with `CODE_SIGN_STYLE = Automatic` and `Developer ID Application`, Xcode fails the build with "conflicting provisioning settings". Keep signing settings out of the `settings:` block in `project.yml`: they would override the xcconfig. Releases are signed with Developer ID and notarised by `scripts/release.sh`; [docs/releasing.md](docs/releasing.md) has the one-time setup and the steps.

## Pull requests

- Keep it small and focused, and fill in the template.
- Tick the Definition of Done in the template (it mirrors [AGENTS.md](AGENTS.md#definition-of-done)) and explain anything you leave unticked.
- Include the preview images of any scene you changed.
- Open an ADR first (see [docs/adr](docs/adr/README.md)) before adding a dependency, changing a target's dependencies, or changing how the app is signed, sandboxed or built.
