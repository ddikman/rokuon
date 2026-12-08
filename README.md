# Rokuon 録音

Rokuon (録音, Japanese for "recording") is a small, free, open-source app for macOS. It does three things: it plays audio files from one list, it records from a microphone with one button, and it converts files to other formats. It is written in Swift and SwiftUI, with no third-party packages. The window is always dark, round and minimal: near-black with a lime accent.

<p align="center">
  <img src="docs/images/app-playing.png" width="400" alt="The Rokuon window while a file plays. At the top are the file name, a line with its format, sample rate and channels, a scrub bar with the elapsed and remaining time, and the previous, play, next and record buttons. Below is the playlist, with the playing row marked, and a footer with the track count and the microphone menu.">
  <img src="docs/images/app-recording.png" width="400" alt="The Rokuon window while recording. A RECORDING label with the elapsed time, a row of blocks that shows the input level, the name of the new file and a Stop button take the place of the playback controls. The playlist and the footer stay below.">
</p>

## What it does

**Play**

- Keep one list. Add files or whole folders by dragging them onto the window, with File > Open (⌘O) or the **+** button, or from Finder with Open With or by dropping them on the Dock icon. Opening files from Finder or the Dock also starts playing the first one. The list is still there the next time you open the app.
- Play and pause with Space. Go to the next or previous track with ⌘→ and ⌘←. A scrub bar shows the elapsed and the remaining time. When a track ends, the next one starts.
- Drag rows to reorder them, or drag them out to Finder and other apps as files. Press Delete to remove the selected rows from the list. The files themselves are not touched.

**Record**

- Start and stop with one button or ⌘R. Playback pauses while you record. The first time, macOS asks for microphone access.
- Choose the microphone and the format, WAV or M4A, in the menu in the footer. Rokuon remembers both. The starting microphone is System Default, which follows whatever input macOS has selected.
- A level meter and the elapsed time show while you record. The file goes to `~/Music/Rokuon/`, is named like `Recording 2026-12-08 at 14.32.10.wav` and is added to the end of the list.
- If you quit the app, close the window or lose the microphone, the recording stops and what was captured is kept.

**Convert**

- Select one or more rows, then choose Convert To in the context menu or the File menu: WAV, AIFF, M4A (AAC), Apple Lossless or FLAC.
- The result is saved next to the original, with the same name and the new extension. A name that is taken gets ` 2`, ` 3` and so on added. If the original's folder is read-only, the result goes to `~/Music/Rokuon/Converted/`.
- Conversion runs in the background, one file at a time, with a progress bar and a Cancel button. Converted files are not added to the list.
- The sample rate and the number of channels are kept where the format allows it. A file with more than two channels converts only to WAV and AIFF.

## Formats

| | Formats |
|---|---|
| Opens | Any audio file macOS can decode, for example MP3, M4A (AAC or Apple Lossless), WAV, AIFF and FLAC. Ogg Vorbis and Opus play on macOS 26. |
| Saves a recording as | WAV (the default) or M4A |
| Saves a conversion as | WAV, AIFF, M4A (AAC), Apple Lossless or FLAC |

- Rokuon accepts a file when macOS lists its type as audio, or when its extension is `.ogg`, `.oga`, `.opus` or `.flac`. It then opens the file to check that macOS can read it. A file that fails the check is not added, and a message says how many were skipped.
- Ogg Vorbis and Opus were verified on macOS 26 only. The app targets macOS 15.
- There is no MP3, Ogg or Opus export. Rokuon saves only formats that macOS can encode itself, and it does not bundle ffmpeg.
- A WAV recording cannot be larger than 4 GB, which is about 12 hours of 48 kHz mono audio.

## Your files are safe

Rokuon never overwrites or deletes a file that you own. A recording or a conversion that would land on a name that is taken gets ` 2`, ` 3` and so on added instead. Removing a row only takes it off the list. The only files Rokuon removes are ones it made itself, such as the half-written output of a conversion you cancel.

## Status

**pre-release: recording has not been verified on real hardware by the authors' automation; please report issues.**

Signing and notarisation have not been exercised yet: the release script and its guide ([docs/releasing.md](docs/releasing.md)) exist, but their signing, notarisation and stapling steps have not been run. There are no downloadable builds, so to try Rokuon you build it from source.

## Build from source

Rokuon was built and tested with Xcode 27.2, Swift 6.4 and macOS 26. The app targets macOS 15, and `Package.swift` asks for Swift 6.2 or later, but nothing older than the versions above has been tried.

Clone the repository, then run this in its folder:

```sh
make run      # builds the Debug app and opens it
```

All the commands (`make` on its own runs `make help`):

```
make help            list the commands
make build           build every package target (swift build); prints no warnings
make test            run the tests (swift test)
make lint            check the formatting (swift format lint --strict)
make format          fix the formatting in place
make previews        render the UI scenes to .build/previews/*.png
make app             build the Debug app into build/DerivedData/Build/Products/Debug/Rokuon.app
make run             build the app and open it
make project         regenerate App/Rokuon.xcodeproj and App/Info.plist from App/project.yml (needs XcodeGen)
make icon            regenerate the app icon set with scripts/generate-app-icon.swift
make release-build   build the Release app, ad-hoc signed, into build/DerivedData
make clean           remove .build and build
```

Local builds are ad-hoc signed, so macOS may ask for microphone access again after a rebuild. [CONTRIBUTING.md](CONTRIBUTING.md) has the workflow and what a good pull request looks like.

## Project layout

```
Package.swift   the Swift package that holds every module
Sources/        one folder per module, listed below
Tests/          a test target for every module except PreviewRenderer and RokuonTestSupport
App/            the thin Xcode app target; project.yml generates the committed Rokuon.xcodeproj
scripts/        generate-app-icon.swift draws the app icon; release.sh builds, signs, notarises and zips a release
docs/           architecture.md, releasing.md, adr/ (decision records), superpowers/ (design spec and plan)
Makefile        the commands above
AGENTS.md       the project rules for contributors and coding agents
```

| Module | What it holds |
|---|---|
| `RokuonCore` | the shared kernel, with no UI: time formatting, file naming, audio file info, supported types |
| `DesignSystem` | colours, spacing, fonts and reusable controls; knows nothing about audio |
| `LibraryFeature` | the list: tracks, saving and loading it, the list view |
| `PlayerFeature` | playback, the now-playing header and the transport controls |
| `RecorderFeature` | capture, microphones, the level meter and the recording controls |
| `ConverterFeature` | conversion, the queue and the status strip |
| `AppFeature` | connects the features: window, menus and lifecycle |
| `PreviewRenderer` | a development tool that renders the UI scenes to PNG |
| `RokuonTestSupport` | helpers for tests: tone files, fixtures, temporary directories |

The four features never import each other. They meet only in `AppFeature`. [docs/architecture.md](docs/architecture.md) explains how the modules fit together and how to add one, and [AGENTS.md](AGENTS.md) holds the rules for changing the code.

## Roadmap

Possible later work, taken from the design spec:

- MP3 and Ogg export, through a bundled audio-only LGPL build of ffmpeg
- media keys and Now Playing
- trimming
- a waveform display
- a Japanese localisation
- a Homebrew cask
- automatic updates

## License

Rokuon is released under the [MIT License](LICENSE), copyright 2026 David Dikman. The Poppins typeface that the app bundles is licensed separately, under the Open Font License 1.1. Its text is in [Sources/DesignSystem/Resources/Fonts/OFL.txt](Sources/DesignSystem/Resources/Fonts/OFL.txt).
