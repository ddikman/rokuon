# AGENTS.md

Rokuon (録音) is a small, free, MIT-licensed native macOS app: Swift 6 language mode, SwiftUI, macOS 15.0 deployment target, bundle id `se.greycastle.rokuon`, Apple frameworks only.
It plays common audio files from one list, records from a microphone with one button, and converts files to WAV, AIFF, M4A (AAC), Apple Lossless or FLAC.
It is always dark, round and minimal, styled after the Greycastle homepage: near-black with a lime accent.

Read when the trigger applies:

- `docs/superpowers/specs/2026-12-08-rokuon-v1-design.md`: any question of behaviour, wording or looks. It wins over the plan and over this file; report a conflict instead of choosing silently.
- `docs/architecture.md`: adding a module or feature slice, wiring features together, changing a pattern.
- `docs/adr/`: touching a settled decision (dependencies, sandboxing, module layout, the Xcode project). Record a new decision there.
- `docs/releasing.md`: cutting a release, or touching `scripts/release.sh`, signing or notarisation.

## Commands

```
make build      swift build; prints no warnings
make test       swift test (Swift Testing)
make lint       swift format lint --strict; exits 0 (make format fixes in place)
make previews   render UI scenes to .build/previews/*.png (one scene: swift run PreviewRenderer .build/previews <name>)
make app        build the Debug app into build/DerivedData/Build/Products/Debug/Rokuon.app; needs no XcodeGen
make run        make app, then open it
make project    regenerate App/Rokuon.xcodeproj and App/Info.plist from App/project.yml (brew install xcodegen); commit both
make icon       regenerate the app icon set from scripts/generate-app-icon.swift (the output is committed)
make release-build   build the Release app, ad-hoc signed, into build/DerivedData; needs no developer account
make clean      remove .build and build
```

`make app` prints one Xcode line, `appintentsmetadataprocessor ... warning: Metadata extraction skipped`. It is Xcode noise with no project-side fix; every other warning is yours.

## Modules

| Module | Owns | Depends on |
|---|---|---|
| `RokuonCore` | UI-free kernel: time formatting, file naming, audio file info, supported types, AAC encoder limits (`AACEncoding`), directories, `Ticker`, `Logger.rokuon`, `Error.logSummary` | nothing |
| `DesignSystem` | tokens, fonts, reusable controls; knows nothing about audio | nothing |
| `LibraryFeature` | the list: tracks, persistence, list UI | `RokuonCore`, `DesignSystem` |
| `PlayerFeature` | playback engine, now-playing header, transport | `RokuonCore`, `DesignSystem` |
| `RecorderFeature` | capture engine, devices, level meter, recording UI | `RokuonCore`, `DesignSystem` |
| `ConverterFeature` | conversion engine, queue, status UI | `RokuonCore`, `DesignSystem` |
| `AppFeature` | composition root: wires features, window, menus, lifecycle | all of the above |
| `PreviewRenderer` | dev tool: renders scenes to PNG | the modules it renders |
| `RokuonTestSupport` | test helpers: tone files, fixtures, temporary directories | `RokuonCore` |
| `App/` | Xcode shell: `@main`, Info.plist, entitlements, assets, signing | `AppFeature` |

Features meet only in `AppFeature`, by passing `URL`s and closures; they never import each other. `Package.swift` fixes each target's dependencies. Changing one, or adding any third-party package, needs an ADR the maintainer has approved first. Every module except `PreviewRenderer` and `RokuonTestSupport` has a `<Module>Tests` target.

## Where does this go?

| You are adding | It goes in |
|---|---|
| Something a second feature needs | `RokuonCore`; until then it stays in its feature |
| A colour, spacing, radius, font or reusable control | `DesignSystem` |
| Behaviour of one feature | that feature's folder; files sit side by side and are named for what they are (`LibraryStore.swift`, `TrackRow.swift`), never in `Models/`, `Views/` or `Services/` |
| Behaviour that crosses features (play next on finish, recording pauses playback, menus, window, file opens) | `AppFeature` |
| A test fixture or helper | `RokuonTestSupport` |
| A UI scene to review | `Sources/PreviewRenderer/Scenes+<Feature>.swift` (a new feature's list also goes into `SceneRegistry.all`) |
| An Info.plist key or build setting | `App/project.yml`, then `make project` (entitlements: `App/Rokuon.entitlements`) |
| A build, asset or release script | `scripts/` (`make lint` checks the Swift there too) |

## Feature slice

Each feature folder holds, side by side:

1. One `@Observable` main-actor model (`LibraryStore`, `PlayerModel`, `RecorderModel`, `ConverterModel`). Views are thin and read it.
2. A protocol, the seam over hardware and I/O (`PlaybackEngine`, `RecordingEngine`, `ConversionEngine`, `LibraryPersistence`).
3. The live engine behind the seam. The model's initialiser takes its engine explicitly, with no default, so a test or a preview cannot get the real one by leaving an argument out. A `live()` factory on the model (`PlayerModel.live()`) supplies the real engine, and only `AppModel.live()` calls it. `LibraryStore` has no factory: `AppModel` chooses its persistence. Dependencies arrive through initialisers; there are no singletons and no global mutable state.
4. A `public` fake of the seam (`FakePlaybackEngine`) for tests, previews and `AppFeature`.
5. Views, built from `DesignSystem` only.
6. A public preview factory that builds the model in each visual state from fakes.
7. Its scenes, listed in `Sources/PreviewRenderer/Scenes+<Feature>.swift`. `SceneRegistry.all` joins the features' lists; a list that is not in it never renders.

## Tests

- Swift Testing only: `import Testing`, `@Test`, `#expect`. Write the test first and watch it go red.
- Drive models through their public API with fakes at the seams. Test engines that need no hardware against real files in a temporary directory (`TemporaryDirectory`, `ToneFile`) and remove it afterwards.
- Touch only the repo and your own temporary directory: no microphone, network, `~/Music` or `~/Library`, and no audible sound. The one real-microphone test runs only with `ROKUON_MIC_TESTS=1`; agents never set it.
- Preferences in a test go in a `UserDefaults` suite named by a path inside the test's temporary directory (`Harness` in `RecorderModelHarness.swift`, `AppHarness`). A plain suite name leaves a file in `~/Library/Preferences`.
- Time comes from an injected clock or `Ticker` (`ManualTicker` in tests). A test never sleeps for a fixed time. Where nothing can be injected, it waits on a condition in short slices with a stated bound: the list's save delay (`becomesTrue` in `LibraryStoreTests`) and the view tests that turn the run loop (`LibraryViewTests`, `RootViewKeyTests`). The opt-in microphone test records for one real second.
- Tests run in parallel on a thread pool as wide as the machine has cores (three on CI). A test that blocks a pool thread from async code (a semaphore wait, `Thread.sleep`) can hang the whole run. Where a blocking gate is the only way (`GatedPersistence`), put those tests in one `@Suite(.serialized)` so only one thread is ever parked.
- UI modules' test targets are main-actor by default, so tests call UI code directly.
- Test output stays clean: no warnings, no stray prints.

## UI

- The UI is always dark. Colours, spacing, radii and fonts come from `DesignSystem` tokens; feature code holds no literal colours or font names. Style every control from tokens so no system blue, gradient or shadow shows.
- Every interactive control has an accessibility label and works from the keyboard. Animations are skipped when Reduce Motion is on. No test checks the labels or Reduce Motion, so read the views you touched for both.
- Render and look: after any UI change run `make previews`, open the PNGs for your scenes with the Read tool, and fix what looks wrong before you report. A UI task is not done until you have looked at it. An offscreen window is never key, so active-selection styling renders inactive.

## Code

- Concurrency: UI modules and their tests are main-actor by default. Pure data types and background work are `nonisolated` and `Sendable`. `NonisolatedNonsendingByDefault` is on, so a `nonisolated async` function runs on its caller's actor: mark heavy work (file probing, conversion, capture start/stop) `@concurrent`. Nothing slow runs on the main actor; honour cancellation.
- Errors: typed errors with plain-English `LocalizedError` messages, worded exactly as the spec or task gives them; models expose a message string to the UI. Shipping code throws; it has no `try!`, force unwraps, implicitly unwrapped optionals or `fatalError`. Lint checks the first three in every file that does not `import Testing`, so test helpers are held to the same rules.
- Logging: `Logger.rokuon("<Module>")` (subsystem `se.greycastle.rokuon`). `print` belongs to `PreviewRenderer`'s command-line output only. An error is logged as `error.logSummary` (its domain and code), never as its description, which holds the person's file paths.

## User files are sacred

Never overwrite or delete a file the user owns. Pick a free name (` 2`, ` 3`, ... via `FileNaming.uniqueURL`), and treat "remove" as removing from the list only. The only files the app deletes are its own half-written outputs.

## Commits

Conventional Commits (`feat(library): ...`, `test(core): ...`, `chore: ...`), small and frequent, on the current branch. Leave pushing to the maintainer.

## Definition of Done

- [ ] `make lint` exits 0 and `make build` prints no warnings
- [ ] `make test` passes with no warnings or stray prints, and every new behaviour has a test that went red first
- [ ] `make app` succeeds when you touched `App/`, `Package.swift` or `AppFeature`
- [ ] UI changes: scenes rendered with `make previews` and the PNGs looked at
- [ ] Colours, spacing, radii and fonts come from tokens; every control is labelled; Reduce Motion is honoured
- [ ] Shipping code has no force unwraps, `try!`, `fatalError` or `print`; diagnostics go through `Logger`
- [ ] No code path overwrites or deletes a user's file
- [ ] No dependency was added and no target dependency changed without an approved ADR
- [ ] Docs match the change (`docs/architecture.md`, an ADR, the README)
- [ ] Commits are Conventional and on the current branch
