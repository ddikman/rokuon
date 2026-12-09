# Rokuon v1 — Design

Date: 2026-12-08 · Status: approved for build (feature list approved by David; the visual
direction and "go build it" given in the same message; everything marked **[call]** is a
decision Claude made on the way and David has not yet reviewed).

## 1. Intent

Rokuon (録音, "recording") is a small, free, open-source macOS app that does three things
simply: plays common audio files from one list, records audio with one button, and converts
files to other formats. It exists because the alternatives are either paid, bloated or not
open. It should feel like a sleek, round, dark little instrument, styled after the Greycastle
homepage (near-black, lime accent, rounded white pixel blocks, Poppins).

## 2. Goals, non-goals, anti-goals

**Goals**

- Open and play the common formats macOS decodes natively.
- Record from any microphone to WAV (default) or M4A with one click.
- Convert one or many files to WAV, AIFF, M4A (AAC), Apple Lossless or FLAC.
- Native Swift + SwiftUI, organised by feature slice, easy for contributors and coding agents.
- Signed and notarised distribution outside the Mac App Store (David has a developer account).

**Non-goals for v1**

- ffmpeg, MP3/OGG/Opus *export*, WMA or other formats macOS cannot decode. (MP3 export is the
  first thing ffmpeg would add later.)
- Trimming or editing, waveform display, tag editing or tag preservation on convert.
- Multiple playlists, repeat/shuffle, an in-app volume control, streaming services.
- A Settings window, localisation, media-key integration, iCloud, an iOS app.
- Deleting or renaming files from inside the app.

**Anti-goals** (it has failed if any of these happen, even if it "works")

- It overwrites, deletes or corrupts a file the user owns.
- A recording is lost because the app was quit, the window was closed or a device vanished.
- It needs a manual or a settings screen to do the three basic jobs.
- It looks like a default grey SwiftUI utility.

## 3. Behaviour

### 3.1 The list

- One list, remembered between launches.
- Ways to add files: drag files or folders anywhere onto the window; **File ▸ Open…** (⌘O);
  the **+** button; Finder's "Open With" or dropping on the Dock icon (these also start
  playing the first opened file).
- Folders are expanded recursively, skipping hidden files and packages, sorted by name.
- A file is a candidate when its type conforms to `public.audio` or its extension is one of
  `ogg`, `oga`, `opus`, `flac`. Candidates are then opened to confirm macOS can decode them.
  Files that cannot be opened are not added; a status message says
  "1 file couldn't be opened" / "N files couldn't be opened".
- Adding a file that is already in the list (same file after resolving symlinks) does not
  duplicate it; the existing row is selected instead.
- New rows are appended at the end, selected, and scrolled into view.
- A row shows: position number, file name with extension, duration (`0:19`, `1:02:03`).
  The playing row is visibly marked.
- Selection behaves like a native Mac list: click, ⇧-click, ⌘-click, arrow keys, ⌘A.
  Rows can be reordered by dragging and dragged out to Finder or other apps as files.
- Double-click or Return plays the row. Delete (⌫) removes the selected rows **from the list
  only**. Removing the playing row stops playback.
- Context menu on the selection: **Play**, **Convert To ▸** (five formats),
  **Show in Finder**, **Remove from List**.
- A file that has been moved is found again through its bookmark. A file that is gone shows
  dimmed with the help text "File not found"; it can be removed and is skipped by
  next/previous.
- Footer summary: `4 tracks · 50 sec`, `1 track · 3 min`, `12 tracks · 1 hr 5 min`,
  `No tracks` when empty.
- Empty state: title "Nothing here yet", body "Drop audio files here, or press Record."
- Persistence: `~/Library/Application Support/Rokuon/library.json`, written atomically
  shortly after each change and on quit. If the file is corrupt, the app starts with an empty
  list and renames the bad file to `library.corrupt.json`, or to `library.corrupt 2.json` and
  so on when that name is taken (never crash, never silently discard).

### 3.2 Playing

- Play/pause with the big button or **Space**. **⌘→** next, **⌘←** previous.
- Previous restarts the track when more than 3 seconds in; otherwise goes to the previous
  playable track. Next on the last track does nothing.
- When a track ends the next playable track starts; after the last one, playback stops.
- The header shows the file name, a meta line such as `MP3 · 44.1 kHz · Stereo`, a scrub bar
  (drag or click to seek), elapsed time and remaining time (`-0:08`).
- Audio goes to the system output device.
- If a file cannot be played, playback stops and the message "Couldn't play *name*." is
  shown. Nothing crashes and no other row is skipped automatically.

### 3.3 Recording

- The record button or **⌘R** starts; the Stop button or **⌘R** stops.
- Starting a recording pauses playback. Playback controls are disabled while recording.
- Format: **WAV** (default) or **M4A**, chosen in the recording options menu and remembered.
  - WAV: 16-bit linear PCM at the device's own sample rate, in mono or stereo.
  - M4A: AAC-LC, 128 kbps mono / 192 kbps stereo, sample rate capped at 48 kHz. Where the
    encoder does not accept that bit rate at the device's sample rate (a headset microphone
    at 16 kHz, for example), the highest bit rate it accepts is used **[call]**.
  - A device with more than two channels is recorded as stereo **[call]**.
- Microphone: the options menu lists input devices plus **System Default** (the default,
  follows macOS). The choice is remembered; if that device is not connected, System Default
  is used.
- While recording: a `RECORDING` label, elapsed time in tenths (`0:12.4`), a live block
  level meter, and the file name.
- Files go to `~/Music/Rokuon/` (created on demand), named
  `Recording 2026-12-08 at 14.32.10.wav` in local time. Names never collide: ` 2`, ` 3`, …
  are appended before the extension.
- On stop the file is finalised, appended to the list, selected and scrolled into view. It
  does not auto-play.
- First use triggers the macOS microphone prompt. If access is denied, the header shows
  "Rokuon needs microphone access to record." with an **Open System Settings** button
  (Privacy & Security ▸ Microphone).
- If the device disappears or capture fails mid-recording, recording stops, whatever was
  captured is kept and added to the list, and a message says what happened.
- Quitting or closing the window while recording first stops and saves the recording.
- Known limit: a WAV file cannot exceed 4 GB (about 12 hours of 48 kHz mono).

### 3.4 Converting

- Select one or more rows, then **Convert To ▸** in the context menu or the File menu:
  **WAV**, **AIFF**, **M4A (AAC)**, **Apple Lossless**, **FLAC**.
- The output goes next to the source with the same base name and the new extension
  (`wav`, `aiff`, `m4a`, `m4a`, `flac`). If that name exists, ` 2`, ` 3`, … are appended.
  Nothing is ever overwritten.
- If the source folder is not writable, the output goes to `~/Music/Rokuon/Converted/` and
  the summary says "Saved to Music/Rokuon/Converted because the original folder is
  read-only."
- Quality rules:
  - Sample rate and channel count are preserved. AAC caps the sample rate at 48 kHz.
    Where a format cannot hold the source's sample rate (AAC encodes at nine standard rates
    only, and nothing is written below 8 kHz), the lowest rate it can hold that is not below
    the source's is used **[call]**.
  - WAV, AIFF, Apple Lossless and FLAC are 24-bit when the source is lossless with more than
    16 bits, otherwise 16-bit.
  - AAC is 256 kbps for stereo and 128 kbps for mono. Where the encoder does not accept that
    bit rate at the output's sample rate (32 kHz and below), the highest bit rate it accepts
    is used **[call]**.
  - A source with more than two channels converts to WAV and AIFF. M4A (AAC), Apple Lossless
    and FLAC refuse it with "*name* has more channels than this format supports." **[call]**
  - Every output is opened again after it is written. One that cannot be read back (FLAC from
    a source shorter than about a tenth of a second, for example) is removed and reported as
    "Couldn't convert *name*." **[call]**
- Conversion runs in the background, one file at a time, in list order. The app stays fully
  usable. A second request while one is running joins the queue.
- A status strip shows `Converting 2 of 5 — name.wav`, a progress bar and **Cancel**.
  Cancel removes the half-written output; finished outputs stay.
- When done: "Converted 5 files" / "Converted 1 file" with **Show in Finder**. With failures:
  "Converted 3 of 5 files" with **Details** listing a plain reason for each failed file
  (the reason names the file).
  When nothing succeeded: "Couldn't convert 2 files" / "Couldn't convert 1 file".
  After cancel: "Conversion cancelled".
- Converted files are **not** added to the list **[call]**: the list stays the way the user
  arranged it, and Show in Finder is the natural next step.
- Quitting during a conversion removes the half-written output. No confirmation dialog.
- Large files are streamed in chunks; a two-hour file must not be loaded into memory.

### 3.5 Window and menus

- One window, always dark. Default 400×640, minimum 360×480, resizable; position and size are
  remembered. Closing the window quits the app **[call]**.
- Menus: **File** (Open… ⌘O, Convert To ▸, Show in Finder, Remove from List ⌫),
  **Controls** (Play/Pause Space, Next ⌘→, Previous ⌘←, Start/Stop Recording ⌘R), plus the
  standard app, Edit, Window and Help menus.
- Every interactive control has a VoiceOver label; everything is reachable from the keyboard;
  animations respect Reduce Motion.

### 3.6 Offering to be the default app

Added 2026-12-09. The reasons and the approaches are in
[2026-12-09-default-app-offer-design.md](2026-12-09-default-app-offer-design.md).

- When Finder hands Rokuon files (Open With, a double-click, a drop on the Dock icon), Rokuon looks at
  the formats of the ones that opened. Files added by dragging onto the window, **File ▸ Open…** or the
  **+** button never bring an offer.
- A format is offered when macOS declares its type, the type conforms to `public.audio` **[call]**,
  Rokuon is not already its default app (judged by bundle identifier **[call]**), and it has not been
  answered before.
- The offer is a card under the list, above the footer. Title: "Open MP3 files in Rokuon by default?",
  naming the format by the opened file's extension in capitals. Body: "Completely optional: Rokuon
  works the same either way. macOS may ask you to confirm." Buttons: **Switch default** (primary) and
  **Leave as is** (secondary).
- One offer shows at a time, in the order the files opened; the next appears when the current one is
  answered.
- Either answer is remembered for that format, which is never offered again. An offer still showing
  when the app quits is made again the next time Finder opens that format.
- **Switch default** asks macOS to make Rokuon the default app for that format, and macOS may ask the
  person to confirm (from macOS 26.4 it does, for each format). Rokuon shows nothing afterwards; a
  failure is logged.
- The offer never blocks: the file plays and everything else works while it shows.

## 4. Visual design

Reference: the Greycastle homepage (colours sampled from David's screenshots).

### 4.1 Tokens

| Token | Value | Use |
|---|---|---|
| `background` | `#0A0A04` | window |
| `surface` | `#14140E` | rows on hover, panels |
| `surfaceRaised` | `#1C1C15` | pressed, selected rows |
| `hairline` | `#43423B` | 1 pt separators, outlines, grid |
| `textPrimary` | `#FFFFFF` | titles, row names |
| `textSecondary` | `#E0E0DE` | body |
| `textMuted` | `#91918D` | meta, durations, footer |
| `textDisabled` | `#6C6A61` | disabled, missing files |
| `accent` | `#BAEE2B` | primary button, progress, playing marker, labels |
| `onAccent` | `#0A0A04` | text and icons on lime |
| `recording` | `#FF5C4D` | record dot and recording state only **[call]** |

- Spacing scale (pt): 2, 4, 8, 12, 16, 24, 32. Radii: 6 (chips), 10 (rows), 16 (panels),
  capsule for buttons and bars. Rounded-rectangle corners are continuous; capsules have circular
  ends, because a stroked continuous capsule draws stray tick marks at its ends.
- Type: **Poppins** (bundled, OFL) Regular / Medium / SemiBold for all UI text, with the
  system font as fallback; the system monospaced font with tabular digits for times.
  Styles: `display` 22 SemiBold · `title` 16 SemiBold · `body` 13 Regular ·
  `bodyStrong` 13 Medium · `caption` 11 Regular · `label` 10 SemiBold, uppercase, tracking
  1.2 pt, lime · `mono` 12 · `monoLarge` 28.
- Motion: 0.15 s quick, 0.25 s standard, ease-out. No motion when Reduce Motion is on.

### 4.2 Signature elements

- **Round**: a large circular lime play button, capsule buttons, round icon buttons, a capsule
  scrub bar with a round thumb.
- **Pixel blocks**: rounded squares that merge into blobs, as in the Greycastle hero art. Used
  for the level meter (a row of blocks lighting up in lime, the top ones in coral when
  clipping), the playing-row marker, and the empty-state art.
- **Labels**: small lime uppercase tracked labels (`PLAYLIST`, `RECORDING`), like the site's
  `EXPERIENCE` label. Thin outlined chips for small facts.
- **Grid**: a faint hairline grid behind the header only.
- **Brand mark**: `録音` beside a tracked `ROKUON` label in the title strip.
- Flat black with hairlines rather than raised grey cards. No gradients, no drop shadows, no
  system blue anywhere.

### 4.3 Layout

```
┌────────────────────────────────────────┐
│ ● ● ●                      録音 ROKUON │  title strip (draggable)
│                                        │
│  stole-money.mp3                       │  now playing: title
│  MP3 · 44.1 kHz · Stereo               │  meta line
│  ━━━━━━━━━●──────────────────────────  │  scrub bar
│  0:05                           -0:08  │  times (mono)
│                                        │
│     ⏮      ( ▶ )      ⏭         ( ● ) │  previous · play · next · record
├────────────────────────────────────────┤
│ PLAYLIST                         ( + ) │
│ 1   1001record261207193739.m4a   0:19  │
│ 2   1001record261207193856.m4a   0:05  │
│ ▮▮  stole-money.mp3              0:13  │  playing row
│ 4   stole-money.mp3              0:13  │
│                                        │
│ ── Converting 2 of 5 — name.wav  ✕ ──  │  status strip (only when active)
├────────────────────────────────────────┤
│ 4 tracks · 50 sec     🎙 System Default ▾│  footer: summary · recording options
└────────────────────────────────────────┘
```

While recording, the now-playing block is replaced by:

```
│  RECORDING                    ● 0:12.4 │
│  ▢▢▢▢▢▢▢▢▢▢▢▢▢▢▢▢▢▢▢▢▢▢▢▢              │  block level meter
│  Recording 2026-12-08 at 14.32.10.wav  │
│               ( ■ Stop )               │
```

## 5. Architecture

### 5.1 Approaches considered

1. **Feature modules in a Swift package + a thin Xcode app target (chosen).** Each feature
   slice is its own package target, so "features never import each other" is enforced by the
   compiler, `swift build` / `swift test` give fast loops without Xcode, and the Xcode project
   holds only the entry point, Info.plist, entitlements and assets.
2. **One Xcode app target with feature folders.** Simpler to start, but slice boundaries are
   only a convention and tests need `xcodebuild`.
3. **A cross-platform shell (Tauri/Electron) around ffmpeg.** Rejected: neither small nor
   native, and it requires the ffmpeg bundling v1 deliberately avoids.

David asked for native Swift/SwiftUI and feature slices; approach 1 is that with teeth.

### 5.2 Modules

| Module | Responsibility | May depend on |
|---|---|---|
| `RokuonCore` | Shared kernel, UI-free: time formatting, file naming, audio file info, supported types, app directories, ticker. Tiny by rule. | — |
| `DesignSystem` | Tokens, fonts, reusable controls. Knows nothing about audio. | — |
| `LibraryFeature` | The list: tracks, persistence, list UI. | `RokuonCore`, `DesignSystem` |
| `PlayerFeature` | Playback engine, now-playing header, transport. | `RokuonCore`, `DesignSystem` |
| `RecorderFeature` | Capture engine, devices, level meter, recording UI. | `RokuonCore`, `DesignSystem` |
| `ConverterFeature` | Conversion engine, queue, status UI. | `RokuonCore`, `DesignSystem` |
| `AppFeature` | Composition root: wires features together, window, menus, lifecycle. | all of the above |
| `PreviewRenderer` | Dev tool: renders named scenes to PNG so UI can be reviewed without a screen. | `AppFeature` |
| `RokuonTestSupport` | Test-only helpers: synthesised tone files, fixtures, temp dirs. | `RokuonCore` |
| `App/` (Xcode target) | `@main`, Info.plist, entitlements, asset catalog. | `AppFeature` |

Rules:

- **Features never import each other.** They exchange `URL`s and closures; `AppFeature` is the
  only place they meet.
- A slice is organised by what it does, not by layer: its model, engine, views and fakes sit
  side by side in one folder. No `Models/`, `Views/`, `Services/` folders anywhere.
- Something moves to `RokuonCore` only when a second feature needs it.
- No third-party dependencies. Adding one needs an ADR.

### 5.3 Patterns

- **State**: one `@Observable` `@MainActor` model per feature (`LibraryStore`, `PlayerModel`,
  `RecorderModel`, `ConverterModel`), plus `AppModel` for cross-feature coordination. Views
  are thin and read the model.
- **Seams**: hardware and I/O sit behind a protocol per feature (`PlaybackEngine`,
  `RecordingEngine`, `ConversionEngine`, `LibraryPersistence`) with a live implementation and
  a public fake. Dependencies are passed through initialisers. An initialiser takes its
  engine explicitly, and the real one is supplied by a `live()` factory **[call]** (the
  model's own, or `AppModel.live()` for the list's persistence), so a test or a preview
  cannot get a real player or microphone by leaving an argument out. No singletons, no
  global mutable state.
- **Concurrency**: Swift 6 language mode. UI modules default to main-actor isolation; pure
  data types and background work are explicitly `nonisolated` and `Sendable`. Long work
  (conversion, probing files) never blocks the main actor and honours cancellation.
- **Errors**: typed errors with plain-English `LocalizedError` messages. Models expose a
  message string for the UI. `os.Logger` (subsystem `se.greycastle.rokuon`, one category per
  module) for diagnostics; no `print`.
- **Testing**: Swift Testing. Models are tested through their public API with fakes at the
  seams; engines that need no hardware (conversion, playback loading, persistence) are tested
  against real temp files. No test touches the microphone, the network, `~/Music` or
  `~/Library`.
- **Audio stack**: `AVAudioPlayer` for playback; `AVCaptureSession` +
  `AVCaptureAudioFileOutput` for recording (device selection and metering built in);
  `AVAudioFile` read/write in chunks for conversion.

## 6. Platform and distribution

- macOS 15.0 or later **[call]**; developed and run only on macOS 26 so far. Universal binary.
- Toolchain: Swift 6.2 or later (built with Xcode 27.2 / Swift 6.4).
- Bundle identifier `se.greycastle.rokuon` (matches David's other apps).
- **Not sandboxed [call]**, hardened runtime on, `com.apple.security.device.audio-input`
  entitlement. Reason: writing a converted file next to its source and remembering arbitrary
  files across launches both fight the sandbox, and the Mac App Store is not a target.
- The Xcode project is generated from `App/project.yml` with XcodeGen and committed, so a
  contributor can clone and open it without extra tools **[call]**.
- Local builds are ad-hoc signed. Release signing uses a Developer ID identity supplied
  through a git-ignored `App/Config/Local.xcconfig`; notarisation is scripted.
- License: MIT, copyright David Dikman **[call]**. Poppins ships under the SIL OFL 1.1.

## 7. Decisions David has not reviewed

All items marked **[call]** above, plus: closing the window quits; no Settings window (mic and
format live in a menu in the footer); the recording colour is coral rather than lime; recorded
WAV is 16-bit; converted files are not added to the list; no deleting files from the app;
Poppins is bundled.

Added while building, from review findings: capsules have circular ends (4.1); a recording
is mono or stereo, and M4A falls back to the highest bit rate the encoder accepts at low
sample rates (3.3); a conversion uses a sample rate and bit rate the format can hold, refuses
more than two channels for M4A, Apple Lossless and FLAC, and reads every output back (3.4);
a model's initialiser has no live default, and a `live()` factory supplies the real engine
(5.3); a second damaged list is kept beside the first, as `library.corrupt 2.json` (3.1).

Added with the default app offer (3.6): only a declared type that conforms to `public.audio` is offered,
any copy of Rokuon counts as Rokuon, the requests to macOS are not chained, and the card does not
animate.

## 8. Later

MP3/OGG export through a bundled LGPL audio-only ffmpeg; media keys and Now Playing; trimming;
waveform; a Japanese localisation; Homebrew cask; automatic updates.
