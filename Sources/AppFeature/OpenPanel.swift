import AppKit
import RokuonCore
import UniformTypeIdentifiers

/// The panel behind File ▸ Open… and the + button: audio files and folders, several at once.
enum OpenPanel {
    /// What the panel lets the person pick: every audio type, and the extensions `SupportedAudio` accepts although an
    /// older system may not know them as audio. Folders can always be picked.
    static var allowedContentTypes: [UTType] {
        [.audio] + SupportedAudio.extraExtensions.sorted().compactMap { UTType(filenameExtension: $0) }
    }

    /// Shows the panel and hands what was picked to `onChoose`. A cancelled panel calls nothing.
    static func present(onChoose: @escaping @MainActor ([URL]) -> Void) {
        let panel = NSOpenPanel()
        panel.message = "Choose audio files or folders to add to the list."
        panel.prompt = "Open"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = allowedContentTypes
        // A panel is a window of its own and does not take the look of the window it was opened from.
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.begin { response in
            guard response == .OK else { return }
            onChoose(panel.urls)
        }
    }
}
