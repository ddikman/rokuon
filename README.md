# Rokuon 録音

Rokuon is a small, free, open-source macOS app that does three things simply: it plays common audio files from one list, records from any microphone with one button, and converts files to other formats. It is native Swift and SwiftUI with no third-party dependencies, always dark, and styled after the Greycastle homepage: near-black, a lime accent and round shapes.

> **Status: in development.** The project skeleton and its guidelines are in place; the features below are being built for v1.

## Planned for v1 (in development)

- **One list.** Add files or folders by dragging them in, File > Open (⌘O), the **+** button, or Finder's Open With and the Dock icon. Reorder rows, remove them from the list (the files are never deleted), and get the list back at the next launch.
- **Play.** Play and pause with Space, next and previous with ⌘→ and ⌘←, scrub bar with elapsed and remaining time. Opens the common formats macOS decodes natively.
- **Record.** One button or ⌘R records from the microphone you choose to WAV or M4A into `~/Music/Rokuon/`. A live level meter shows the input, and a recording is saved even if the app is quit or the microphone disappears.
- **Convert.** Convert one or many files to WAV, AIFF, M4A (AAC), Apple Lossless or FLAC. The result lands next to the original and never overwrites anything. Conversion runs in the background with progress and Cancel.
- **Accessible.** VoiceOver labels, keyboard access and Reduce Motion are part of every control.

## Build from source

You need macOS 15 or later and Xcode with Swift 6.2 or later.

```sh
git clone <this repository>
cd rokuon
make run      # builds the Debug app and opens it
```

`make` lists the other commands (`build`, `test`, `lint`, `previews` and more). See [CONTRIBUTING.md](CONTRIBUTING.md) for the details.

## Project layout

```
Package.swift   Swift package holding every module
Sources/        one folder per module: RokuonCore, DesignSystem, LibraryFeature, PlayerFeature,
                RecorderFeature, ConverterFeature, AppFeature, PreviewRenderer, RokuonTestSupport
Tests/          one test target per module
App/            thin Xcode app target; project.yml generates the committed Rokuon.xcodeproj
docs/           architecture.md, adr/ (decision records), superpowers/ (design spec and plan)
Makefile        build, test, lint, format, project, app, run, previews, clean
AGENTS.md       the project rules for coding agents and contributors
```

How the modules fit together is in [docs/architecture.md](docs/architecture.md).

## License

Rokuon is released under the [MIT License](LICENSE), copyright 2026 David Dikman. The Poppins typeface the app bundles is licensed separately under the SIL Open Font License 1.1.
