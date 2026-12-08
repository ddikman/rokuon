import ConverterFeature
import RecorderFeature
import SwiftUI

/// The File and Controls menus.
///
/// The window's shortcuts are key equivalents of the items here: Space, ⌘←, ⌘→, ⌘R, ⌘O and ⌫. With the list focused two
/// of them have a second route, because AppKit does not always ask the menu: it turns a bare Space into a click on the
/// list's table, so `RootView` handles Space on the list as well, and the list takes ⌫ as its own delete command.
///
/// A `Commands` body is not drawn again when an `@Observable` model changes, so each menu's items are views of their
/// own that read the model. That is what lets a title (Start Recording, Stop Recording) and a disabled state follow it.
public struct RokuonCommands: Commands {
    private let model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some Commands {
        // The window is the only one there is, so the New Window item goes, and the file items take its place.
        CommandGroup(replacing: .newItem) {
            OpenFilesItem(model: model)
            ConvertToMenu(model: model)
            RowItems(model: model)
        }
        CommandMenu("Controls") {
            PlaybackItems(model: model)
            Divider()
            RecordingItem(model: model)
        }
    }
}

/// What the recording item of the Controls menu says, and whether it can be used, in each phase of the recorder.
///
/// It is what the record button shows, restated: the button's own look belongs to `RecorderFeature`.
nonisolated struct RecordingCommand: Equatable {
    let title: String
    /// Only while a recording can be started or stopped: not while one is starting or being saved.
    let isEnabled: Bool

    init(status: RecorderModel.Status) {
        switch status {
        case .idle:
            title = "Start Recording"
            isEnabled = true
        case .starting:
            title = "Start Recording"
            isEnabled = false
        case .recording:
            title = "Stop Recording"
            isEnabled = true
        case .finishing:
            title = "Stop Recording"
            isEnabled = false
        }
    }
}

// MARK: File

private struct OpenFilesItem: View {
    let model: AppModel

    var body: some View {
        Button("Open…") {
            OpenPanel.present { model.openInBackground($0, playFirst: false) }
        }
        .keyboardShortcut("o")
    }
}

private struct ConvertToMenu: View {
    let model: AppModel

    var body: some View {
        let sources = model.conversionSources(for: model.library.selection)
        Menu("Convert To") {
            ConvertMenuItems(sources: sources, model: model.converter)
        }
        .disabled(sources.isEmpty)
    }
}

/// The items that act on the selected rows.
private struct RowItems: View {
    let model: AppModel

    var body: some View {
        let hasSelection = !model.library.selection.isEmpty
        Button("Show in Finder") {
            model.revealSelection()
        }
        .disabled(!hasSelection)
        Button("Remove from List") {
            model.removeSelection()
        }
        .keyboardShortcut(.delete, modifiers: [])
        .disabled(!hasSelection)
    }
}

// MARK: Controls

private struct PlaybackItems: View {
    let model: AppModel

    var body: some View {
        let canControl = model.canControlPlayback
        Button(model.player.status == .playing ? "Pause" : "Play") {
            model.playPause()
        }
        .keyboardShortcut(.space, modifiers: [])
        .disabled(!model.canPlayPause)
        Button("Next") {
            model.next()
        }
        .keyboardShortcut(.rightArrow, modifiers: .command)
        .disabled(!canControl || !model.canGoNext)
        Button("Previous") {
            model.previous()
        }
        .keyboardShortcut(.leftArrow, modifiers: .command)
        .disabled(!canControl || !model.canGoPrevious)
    }
}

private struct RecordingItem: View {
    let model: AppModel

    var body: some View {
        let command = RecordingCommand(status: model.recorder.status)
        Button(command.title) {
            Task { await model.toggleRecording() }
        }
        .keyboardShortcut("r")
        .disabled(!command.isEnabled || model.isTerminating)
    }
}
