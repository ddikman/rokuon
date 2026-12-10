# Architecture

Rokuon is one Swift package at the repository root plus a thin Xcode app target in `App/`. Every feature is its own package target, so the rule "features never import each other" is enforced by the compiler, and `swift build` and `swift test` give a fast loop without Xcode.

This file explains how the code is organised and how to extend it. What the app does is defined by the [design spec](superpowers/specs/2026-12-08-rokuon-v1-design.md); why it is organised this way is recorded in the [ADRs](adr/README.md).

## Module map

| Module | Responsibility | Depends on |
|---|---|---|
| `RokuonCore` | Shared kernel, UI-free: time formatting, file naming, audio file info, supported types, what the AAC encoder takes (`AACEncoding`, shared by the recorder and the converter), app directories, `Ticker`, `Logger.rokuon`, `Error.logSummary`. Tiny by rule. | nothing |
| `DesignSystem` | Tokens, fonts and reusable controls. Knows nothing about audio. | nothing |
| `LibraryFeature` | The list: tracks, persistence, list UI. | `RokuonCore`, `DesignSystem` |
| `PlayerFeature` | Playback engine, now-playing header, transport. | `RokuonCore`, `DesignSystem` |
| `RecorderFeature` | Capture engine, devices, level meter, recording UI. | `RokuonCore`, `DesignSystem` |
| `ConverterFeature` | Conversion engine, queue, status UI. | `RokuonCore`, `DesignSystem` |
| `AppFeature` | Composition root: wires the features together; window, menus, lifecycle. | all of the above |
| `PreviewRenderer` | Dev tool: renders named scenes to PNG so UI can be reviewed without a screen. | `AppFeature` and every module it renders |
| `RokuonTestSupport` | Test-only helpers: synthesised tone files, fixtures, temporary directories. | `RokuonCore` |
| `App/` | Xcode app target: `@main`, Info.plist, entitlements, asset catalog. | `AppFeature` |

Test targets are named `<Module>Tests` and exist for every module except `PreviewRenderer` and `RokuonTestSupport`. Each feature's tests depend on the feature, `RokuonCore` and `RokuonTestSupport`; `AppFeatureTests` also sees all four features, because it builds their public fakes directly.

## Dependencies

An arrow means "depends on". `AppFeature` also depends directly on `RokuonCore` and `DesignSystem`.

```
 App/  (Xcode app target)            PreviewRenderer  (dev tool; also imports what it renders)
        |                                     |
        +-----------------+-------------------+
                          v
                     AppFeature
                          |
      +-------------------+-------------------+-------------------+
      v                   v                   v                   v
LibraryFeature      PlayerFeature      RecorderFeature     ConverterFeature
      |                   |                   |                   |
      +-------------------+---------+---------+-------------------+
                                    v
                         RokuonCore     DesignSystem
                         (no UI)        (no audio)

 RokuonTestSupport --> RokuonCore          (imported by test targets only)
```

`Package.swift` is the contract: its dependency lists are exactly this picture. Changing one is a design decision that needs an ADR.

## How features talk

Features never import each other. They expose plain values and closures, and `AppFeature` connects them: `AppModel` is the one place that knows about every feature.

- When a track ends, the player calls its `onFinished` closure and `AppModel` plays the next playable track from the library. A file that cannot be played, at its start or in the middle, never calls it: the player stops, unloads the file and shows its message, and nothing advances.
- Starting a recording calls the recorder's `onWillStart`, which `AppModel` uses to pause the player. A finished recording arrives through `onFinished`, and `AppModel` appends that file to the library without playing it.
- "Convert To" hands the selected tracks' `URL`s to the converter, which knows nothing about tracks.
- Quitting or closing the window goes through `AppModel.prepareForTermination()`, which `AppDelegate` runs while it asks the system to wait: stop and save a running recording, cancel a running conversion, flush the library. From the moment it starts, nothing new is accepted.
- Files that Finder opens with the app (Open With, a double-click), or that are dropped on its Dock icon, arrive in `AppDelegate.application(_:open:)`, and `AppModel.openFromFinder(_:)` adds them, plays the first, and hands the ones that opened to `DefaultAppOffers`, which may offer to make Rokuon the default app for a format (spec 3.6). Files added any other way (a drop on the window, **File ▸ Open…**, the **+** button) go through `openInBackground` and bring no offer. Files that arrive before the window exists wait in `PendingOpens`. `.onOpenURL` is not used anywhere: while it is attached, the system gives the delegate an empty list.
- The menus are `RokuonCommands`. A `Commands` body is not drawn again when an `@Observable` model changes, so each item that must follow the model (Play or Pause, Start or Stop Recording, a disabled Convert To) is a small view of its own that reads `AppModel`. Space is the one key `RootView` handles itself: with the list focused, which is where a click on a row leaves the keyboard, AppKit turns a bare Space into a click on the table and never asks the menu, so `RootView` also handles Space on the list (`RootViewKeyTests`). The handler sits on the list and not on the window, so it can never take Space from a focused button. ⌫ has a second route too, and needs no code here: the focused list takes it as its own delete command, which removes the same rows as the menu item.

When two features seem to need each other's types, pass a `URL`, a value from `RokuonCore` or a closure instead. A type moves into `RokuonCore` only when a second feature needs it; it is a deliberate step, because the kernel stays tiny.

## Patterns

**State.** One `@Observable` main-actor model per feature (`LibraryStore`, `PlayerModel`, `RecorderModel`, `ConverterModel`) plus `AppModel` for coordination. Views are thin: they read the model and call its methods.

**Seams.** Hardware and I/O sit behind a protocol per feature (`PlaybackEngine`, `RecordingEngine`, `ConversionEngine`, `LibraryPersistence`), each with a live implementation and a `public` fake. `AppFeature` has a seam of its own, `DefaultAppRegistry`, over LaunchServices: which app opens a format, and making Rokuon that app. `WorkspaceDefaultAppRegistry` is its live implementation, over `NSWorkspace`, and `FakeDefaultAppRegistry` its fake. Dependencies arrive through initialisers. An initialiser takes its engine explicitly, with no default, so a test or a preview cannot get a real player, a real microphone or a registry that changes the person's default apps by leaving an argument out; `PlayerModel`, `RecorderModel`, `ConverterModel` and `DefaultAppOffers` each have a `live()` factory that supplies the real engine or registry, and `AppModel.live()` is the only caller. `LibraryStore` has none: `AppModel` chooses its persistence. When `ROKUON_DATA_DIR` names a folder, `AppModel.live()` builds the recorder and the converter itself, with the real engines, so that they write into that folder. There are no singletons and no global mutable state.

**Concurrency.** Swift 6 language mode, with the upcoming features `NonisolatedNonsendingByDefault` and `InferIsolatedConformances` enabled on every target. UI modules and their test targets are main-actor by default (`.defaultIsolation(MainActor.self)`); `RokuonCore`, `RokuonTestSupport` and `RokuonCoreTests` are not. Pure data types and background work are explicitly `nonisolated` and `Sendable`.
`NonisolatedNonsendingByDefault` makes a `nonisolated async` function run on its caller's actor, so heavy work (probing files, conversion, starting and stopping capture) is marked `@concurrent` to leave the main actor. Long work honours cancellation. AVFoundation calls its delegates on its own queue: mark those methods `nonisolated` and hop to the main actor explicitly.
No wait on such a callback is unbounded: the capture engine races each wait against a limit that is passed in (`CaptureLimits`), so a callback that never comes ends in an error instead of a hung app, and tests drive both outcomes without real time.
A report that arrives from another thread (a progress callback, a meter reading) is applied on the main actor only if it still belongs to what is current: give each job a number nobody else has had, carry it in the callback, and drop a report whose number is not the current one, so a late report can never move a status backwards or bring a finished state back (`ConverterModel`).
AVFoundation's audio classes raise Objective-C exceptions, which Swift cannot catch, when a buffer's format does not match the file or converter it is handed to. Make buffers from the `processingFormat` they are read into or written from, and check channel counts and formats before the call.

**Errors.** Typed errors with plain-English `LocalizedError` messages, worded as the spec gives them. Models expose a message string; views show it.

**Logging.** `os.Logger` with subsystem `se.greycastle.rokuon` and one category per module, obtained with `Logger.rokuon("<Module>")`. `DesignSystem` depends on nothing, so it makes its logger by hand with the same subsystem and the category `DesignSystem`. `print` is reserved for `PreviewRenderer`'s command-line output. An error goes into the log as `error.logSummary`, its domain and code, and never as `String(describing: error)`: the description of a file error holds the whole path of the person's file (`NSFilePath`, `NSURL`), and with `privacy: .public` it would reach the system log in clear text, undoing the redaction of the file name beside it.

**Design system.** Colours, spacing, radii, motion and the type scale are tokens (`Theme`, `RokuonTextStyle`, `.rokuonText`), and features take every one of them from there. Call `Fonts.registerIfNeeded()` before the first view exists, or Poppins silently renders as the system font. A button reads its hover, pressed, focus and disabled look from a `ControlState` and draws it in a face view that holds no state of its own, so `DesignSystemGallery` can show every state in a render that cannot hover or press anything. Draw capsules with `Capsule(style: .circular)`: a stroked continuous capsule leaves stray tick marks at its ends. The `design-system-gallery` scene is where a change to a token or a control gets looked at.

**Testing.** Swift Testing. Models are tested through their public API with fakes at the seams. Engines that need no hardware (conversion, playback loading, persistence) are tested against real files in a temporary directory. No test touches the microphone, the network, `~/Music` or `~/Library`.

**Audio stack.** `AVAudioPlayer` for playback; `AVCaptureSession` with `AVCaptureAudioFileOutput` for recording (device selection and metering built in); `AVAudioFile` read and written in chunks for conversion. `AVAudioFile(forWriting:)` replaces a file that is already there, so a writer claims its destination first with `O_CREAT | O_EXCL` (which also refuses a link) and removes the output on failure only if it created it.

## Looking at the UI

Nobody reviewing a change can see a screen, so `PreviewRenderer` renders named scenes to PNG: `make previews` writes `.build/previews/<scene>.png`, and `swift run PreviewRenderer .build/previews <filter>` renders only scenes whose name contains the filter. Open the PNGs with an image viewer or the Read tool.

Each feature lists its scenes in `Sources/PreviewRenderer/Scenes+<Feature>.swift`, built from its preview factory (the model in each visual state, backed by fakes), and `SceneRegistry.all` joins the lists: a list that is not in it never renders. Scenes render in a never-shown window forced to dark appearance at 2x, so the output does not depend on the display or the system appearance. Because that window is never key, anything that depends on the window being active, such as the accent-coloured list selection, renders in its inactive style. CI does not run the renderer: it needs a window-server session, which a headless runner may not have.

## Adding a feature slice

A slice is a feature module end to end. Work in this order; it is done when the Definition of Done in `AGENTS.md` is ticked.

1. **Name it** after what the user does, with one short word such as `Library` or `Player`. `<Feature>` below stands for that word, so the module is `<Feature>Feature` (`LibraryFeature`). If it seems to need another feature's data, pass a `URL` or a closure through `AppFeature` instead of a dependency.
2. **Declare the targets** in `Package.swift`: a target `<Feature>Feature` depending on `RokuonCore` and `DesignSystem` only, and a test target `<Feature>FeatureTests` depending on the feature, `RokuonCore` and `RokuonTestSupport`, both with `uiSwiftSettings`. Add the feature to `AppFeature`, `PreviewRenderer` and `AppFeatureTests`. A new module needs an ADR the maintainer has approved first.
3. **Lay out the folder** `Sources/<Feature>Feature/` with files side by side, named for what they are: the engine protocol, the live engine, the `public` fake, the model, the views and the preview factory. No `Models/`, `Views/` or `Services/` folders.
4. **Write the model tests first**, against the fake engine, and watch them go red. Then write the model until they pass. Test the live engine only where it needs no hardware, against real files in a temporary directory.
5. **Build the views** from `DesignSystem` tokens and controls. Give every interactive control an accessibility label and honour Reduce Motion.
6. **Add the scenes**: `Scenes+<Feature>.swift` in `PreviewRenderer`, and add its list to `SceneRegistry.all`. Run `make previews`, look at the PNGs and fix what looks wrong.
7. **Wire it in `AppFeature`**: give the model a `live()` factory that builds it with the real engine, call it in `AppModel.live()` and the model's preview factory in `AppModel.preview(_:)`, connect the closures, add menu commands, and test the cross-feature behaviour in `AppFeatureTests`.
8. **Finish**: run `make lint && make build && make test && make app`, update this file if the structure changed, and commit with a Conventional message whose scope is the lower-case feature word, such as `feat(library): ...`.
