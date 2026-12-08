import AppKit
import Foundation

/// Showing files in Finder, for Show in Finder in the row menu and the File menu.
public enum FinderReveal {
    /// Opens a Finder window with each of `urls` selected. The files are only looked at: nothing is moved or changed.
    public static func reveal(_ urls: [URL]) {
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }
}
