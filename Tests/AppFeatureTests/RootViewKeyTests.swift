import AppKit
import Foundation
import LibraryFeature
import PlayerFeature
import RecorderFeature
import SwiftUI
import Testing

@testable import AppFeature

/// Whether this process can host a window at all. Without a login session (a build machine reached over ssh, say),
/// there is no window server for AppKit to talk to, and these tests are skipped instead of failing the run.
private nonisolated let canHostWindows = CGSessionCopyCurrentDictionary() != nil

/// Space in the real window, which a scene cannot show: with the list focused, which is where a click on a row leaves
/// the keyboard, AppKit turns a bare Space into a click on the list's table and never asks the Controls menu, so the
/// list has to handle Space itself. Spec 3.2 promises "Play/pause with the big button or Space".
///
/// `RootView` is in a window that is never ordered in, so nothing appears on screen and no other app loses the focus.
/// Nothing is posted to the system: a key is built here and handed to `window.sendEvent(_:)`. The window is a subclass
/// whose `noResponder(for:)` writes a key nobody took down instead of sounding the system beep. It is never the key
/// window, and no button in it can take the focus, so what a window in front does and what Space does to a focused
/// button are not shown here.
///
/// One test swaps the application's main menu for a scratch one, so the suite runs one test at a time.
@Suite(.serialized, .timeLimit(.minutes(1)), .enabled(if: canHostWindows, "needs a login session to host a window"))
struct RootViewKeyTests {
    // MARK: Space on the focused list

    /// The state after a click on a row: the table has the focus and the row is selected.
    @Test func spaceOnTheFocusedListPlaysThenPauses() async throws {
        let host = try await KeyHost.make(tracks: ["one", "two", "three", "four"])
        defer { host.close() }
        let row = host.tracks[1]
        try await host.focusList(selecting: 1)

        try host.pressSpace()
        await host.settle { host.player.status == .playing }
        #expect(host.player.status == .playing, "Space did not start the selected row")
        #expect(host.model.nowPlayingID == row.id)

        try host.pressSpace()
        await host.settle { host.player.status == .paused }
        #expect(host.player.status == .paused, "Space did not pause what plays")
        #expect(host.model.nowPlayingID == row.id)

        try host.pressSpace()
        await host.settle { host.player.status == .playing }
        #expect(host.player.status == .playing, "Space did not resume what is paused")
        #expect(host.model.nowPlayingID == row.id)
    }

    @Test func spaceOnTheFocusedListWithNoSelectionPlaysTheFirstRow() async throws {
        let host = try await KeyHost.make(tracks: ["one", "two", "three", "four"])
        defer { host.close() }
        let first = host.tracks[0]
        try await host.focusList(selecting: nil)
        #expect(host.library.selection.isEmpty)

        try host.pressSpace()
        await host.settle { host.player.status == .playing }

        #expect(host.player.status == .playing, "Space did not start the first row")
        #expect(host.model.nowPlayingID == first.id)
    }

    /// A key held down sends a stream of repeats after its first press. Only the first press counts, or a held Space
    /// would pause and resume at the pace of the keyboard's repeat.
    @Test func aRepeatedSpaceDoesNotToggle() async throws {
        let host = try await KeyHost.make(tracks: ["one", "two", "three", "four"])
        defer { host.close() }
        let row = host.tracks[1]
        try await host.focusList(selecting: 1)

        try host.pressSpace(isARepeat: true)
        await host.turn(10)
        #expect(host.player.status == .idle, "a repeat started the row")

        try host.pressSpace()
        await host.settle { host.player.status == .playing }
        #expect(host.player.status == .playing, "the press itself did not start the row")
        #expect(host.model.nowPlayingID == row.id)

        for _ in 1...3 {
            try host.pressSpace(isARepeat: true)
        }
        await host.turn(10)
        #expect(host.player.status == .playing, "a repeat paused what plays")

        try host.pressSpace()
        await host.settle { host.player.status == .paused }
        #expect(host.player.status == .paused, "the repeats were counted as presses")
    }

    /// The menu item takes no key with a modifier held, and the list's handler takes exactly the menu item's key.
    @Test func aSpaceWithAModifierHeldIsLeftAlone() async throws {
        let host = try await KeyHost.make(tracks: ["one", "two", "three", "four"])
        defer { host.close() }
        try await host.focusList(selecting: 1)

        for modifier: NSEvent.ModifierFlags in [.shift, .option] {
            try host.pressSpace(modifiers: modifier)
        }
        await host.turn(10)
        #expect(host.player.status == .idle, "a Space with a modifier held started the row")

        try host.pressSpace(modifiers: .capsLock)
        await host.settle { host.player.status == .playing }
        #expect(host.player.status == .playing, "Caps Lock is not a modifier of the key; Space should have played")
    }

    /// While a recording is under way the playback controls do nothing, because whatever played would be on the
    /// recording. The list's Space is one of them, and it comes back when the recording ends.
    @Test func spaceOnTheFocusedListDoesNothingWhileRecording() async throws {
        let host = try await KeyHost.make(tracks: ["one", "two", "three", "four"])
        defer { host.close() }
        try await host.focusList(selecting: 1)
        await host.model.toggleRecording()
        #expect(host.harness.recorder.status == .recording)
        #expect(!host.model.canPlayPause)

        try host.pressSpace()
        await host.turn(10)

        #expect(host.player.status == .idle, "Space played while a recording was under way")
        #expect(host.model.nowPlayingID == nil)
        #expect(host.harness.playback.loadedURL == nil)

        await host.model.toggleRecording()
        #expect(host.harness.recorder.status == .idle)
        #expect(host.model.canPlayPause)
        try await host.focusList(selecting: nil)

        try host.pressSpace()
        await host.settle { host.player.status == .playing }
        #expect(host.player.status == .playing, "Space did not come back when the recording ended")
    }

    // MARK: One toggle

    /// The Controls menu has Space too, and a press must not be counted by both. With the list focused AppKit never
    /// asks the menu, so the list's handler is the one that acts; with nothing focused the handler is not in the way
    /// and the menu item acts, once.
    @Test func oneSpaceTogglesOnce() async throws {
        let host = try await KeyHost.make(tracks: ["one", "two", "three", "four"])
        defer { host.close() }
        let menuItem = PlayPauseMenuItem(model: host.model)
        let savedMenu = NSApplication.shared.mainMenu
        NSApplication.shared.mainMenu = menuItem.menu
        defer { NSApplication.shared.mainMenu = savedMenu }
        let row = host.tracks[1]

        try await host.focusList(selecting: 1)
        try host.pressSpace()
        await host.settle { host.player.status != .idle }
        #expect(host.player.status == .playing, "one Space on the list should be one toggle, from idle to playing")
        #expect(host.model.nowPlayingID == row.id)
        await host.turn(10)
        #expect(host.player.status == .playing, "the same Space was counted a second time")
        #expect(menuItem.fired == 0, "the menu item was asked as well as the list")

        host.focusWindowItself()
        try host.pressSpace()
        await host.settle { host.player.status != .playing }
        #expect(host.player.status == .paused, "one Space with nothing focused should be one toggle, to paused")
        await host.turn(10)
        #expect(host.player.status == .paused, "the same Space was counted a second time")
        #expect(menuItem.fired == 1, "the menu item should have acted once")
    }
}

// MARK: - The window

/// A window that never beeps. A key nobody takes falls off the end of the responder chain into `noResponder(for:)`,
/// which sounds the system beep; this one writes the call down instead.
private final class QuietWindow: NSWindow {
    private(set) var unhandled: [Selector] = []

    override func noResponder(for eventSelector: Selector) {
        unhandled.append(eventSelector)
    }

    func forgetUnhandled() {
        unhandled = []
    }
}

/// `RootView` over an `AppModel` with fakes at every seam, in a window that is never shown, and the means to press keys
/// in it.
private final class KeyHost {
    let harness: AppHarness
    let window: QuietWindow

    var model: AppModel { harness.model }
    var library: LibraryStore { harness.library }
    var player: PlayerModel { harness.player }
    var tracks: [Track] { harness.library.tracks }

    /// The list holds `names` as files of its own, and the window shows it.
    static func make(tracks names: [String]) async throws -> KeyHost {
        let harness = try AppHarness()
        do {
            try await harness.addTracks(names)
        } catch {
            harness.tearDown()
            throw error
        }
        return KeyHost(harness: harness)
    }

    private init(harness: AppHarness) {
        self.harness = harness
        _ = NSApplication.shared
        window = QuietWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 640),
            styleMask: [.titled],
            backing: .buffered,
            defer: false,
        )
        window.isReleasedWhenClosed = false  // ARC owns the window; AppKit must not release it a second time on close()
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: RootView(model: harness.model).frame(width: 400, height: 640))

        // The override is what keeps an unhandled key from sounding the beep: show that it is the one that runs.
        window.noResponder(for: #selector(NSResponder.keyDown(with:)))
        #expect(window.unhandled == [#selector(NSResponder.keyDown(with:))], "the window can still beep")
        window.forgetUnhandled()
    }

    func close() {
        window.close()
        harness.tearDown()
    }

    // MARK: Looking

    /// The table behind the list, once SwiftUI has made it.
    var table: NSTableView? {
        window.contentView.flatMap(Self.firstTable(in:))
    }

    private static func firstTable(in view: NSView) -> NSTableView? {
        if let table = view as? NSTableView {
            return table
        }
        return view.subviews.lazy.compactMap { firstTable(in: $0) }.first
    }

    // MARK: Doing

    /// Puts the keyboard focus on the list's table, as a click on a row leaves it, with row `row` selected, or none.
    func focusList(selecting row: Int?) async throws {
        await settle { (table?.numberOfRows ?? 0) == tracks.count }
        let table = try #require(table, "the list has no table")
        #expect(table.numberOfRows == tracks.count, "the table does not show the rows")
        #expect(window.makeFirstResponder(table), "the table would not take the focus")
        if let row {
            let id = tracks[row].id
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            await settle { library.selection == [id] }
            #expect(library.selection == [id], "the store did not follow the table's selection")
        } else {
            table.deselectAll(nil)
            await settle { library.selection.isEmpty }
            #expect(library.selection.isEmpty, "the store did not follow the table's selection")
        }
        // SwiftUI hears which key handlers the focused view has a turn or two of the run loop after the focus moved.
        await turn(10)
        #expect(window.firstResponder === table, "the focus left the table")
    }

    /// Nothing focused: the window itself is the first responder, where a key goes to the menu.
    func focusWindowItself() {
        #expect(window.makeFirstResponder(window), "the window would not take the focus")
        #expect(window.firstResponder === window)
    }

    /// The Space bar going down, handed to the window as it would hand a key to the app's front window.
    func pressSpace(modifiers: NSEvent.ModifierFlags = [], isARepeat: Bool = false) throws {
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                characters: " ",
                charactersIgnoringModifiers: " ",
                isARepeat: isARepeat,
                keyCode: 49,
            )
        )
        window.sendEvent(event)
    }

    // MARK: Waiting

    /// Lets the run loop turn until `condition` holds, because SwiftUI and AppKit finish what a test has just done over
    /// several turns of it. It waits for the condition, not for a length of time, and the limit only keeps a broken
    /// window from hanging the run. Says whether the condition held.
    @discardableResult
    func settle(timeout: TimeInterval = 5, until condition: () -> Bool) async -> Bool {
        let deadline = Date(timeIntervalSinceNow: timeout)
        while !condition() {
            guard Date() < deadline else { return false }
            turnOnce()
            await Task.yield()
        }
        return true
    }

    /// Lets the run loop turn a fixed number of times, for what should not happen: there is nothing to wait for.
    func turn(_ times: Int) async {
        for _ in 0..<times {
            turnOnce()
            await Task.yield()
        }
    }

    private func turnOnce() {
        window.contentView?.layoutSubtreeIfNeeded()
        RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
    }
}

// MARK: - The menu

/// A main menu with the one item that matters here: Play and Pause on a bare Space, doing what the Controls menu's item
/// does. It stands in for the real menu, which SwiftUI builds only in a running app, and counts how often it acted.
private final class PlayPauseMenuItem: NSObject {
    let menu = NSMenu(title: "Scratch")
    private let model: AppModel
    private(set) var fired = 0

    init(model: AppModel) {
        self.model = model
        super.init()
        let item = NSMenuItem(title: "Play", action: #selector(playPause(_:)), keyEquivalent: " ")
        item.keyEquivalentModifierMask = []
        item.target = self
        let controls = NSMenu(title: "Controls")
        controls.addItem(item)
        let controlsItem = NSMenuItem(title: "Controls", action: nil, keyEquivalent: "")
        controlsItem.submenu = controls
        menu.addItem(controlsItem)
    }

    @objc private func playPause(_ sender: Any?) {
        fired += 1
        model.playPause()
    }
}
