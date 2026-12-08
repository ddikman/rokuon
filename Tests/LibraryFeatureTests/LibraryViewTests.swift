import AppKit
import Foundation
import LibraryFeature
import RokuonTestSupport
import SwiftUI
import Testing

/// Whether this process can host a window at all. Without a login session (a build machine reached over ssh, say),
/// there is no window server for AppKit to talk to, and these tests are skipped instead of failing the run.
private nonisolated let canHostWindows = CGSessionCopyCurrentDictionary() != nil

/// What a real window does with the list, which the preview scenes cannot show: that the system's own highlight stays
/// off, which keys reach the caller, and that the selection of the store and the selection of the table follow each
/// other.
///
/// Each test puts the list in a window that is never ordered in, so nothing appears on screen and no other app loses
/// the focus. Nothing is posted to the system: a key is handed to the table's own `keyDown(with:)`.
///
/// That window is never the key window, and only the key window turns a key into the command it stands for (the Delete
/// key into `deleteBackward:`). Return needs no such step, so it is pressed for real; Delete is pinned at the command
/// the key makes, which is what `onDeleteCommand` receives, sent to the table that has the focus.
@Suite(.serialized, .enabled(if: canHostWindows, "needs a login session to host a window"))
struct LibraryViewTests {
    // MARK: The system's highlight

    @Test func theListSwitchesOffTheSystemHighlight() {
        let host = ListHost(store: .preview(selected: [1]))
        defer { host.close() }

        #expect(host.settle { host.systemHighlightIsOff }, "the table still draws its own highlight")
    }

    /// The empty state replaces the list, and with it the table. The table that comes back is a new one, with the
    /// system's highlight on again, so the switch has to be thrown a second time.
    @Test func theHighlightStaysOffWhenTheListEmptiesAndFillsAgain() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let file = try ToneFile.make(named: "a", in: directory.url)
        let store = LibraryStore(persistence: InMemoryLibraryPersistence(), saveDelay: .seconds(60))
        await store.add([file])
        let host = ListHost(store: store)
        defer { host.close() }
        #expect(host.settle { host.systemHighlightIsOff }, "the table still draws its own highlight")

        store.remove(Set(store.tracks.map(\.id)))
        #expect(host.settle { host.table == nil }, "the empty state should have taken the list's place")

        await store.add([file])
        #expect(host.settle { host.systemHighlightIsOff }, "the new table draws its own highlight")
    }

    // MARK: Keys

    /// The Delete key, the forward delete key and Edit > Delete all end in the same place.
    @Test(arguments: ListHost.Command.allCases)
    func deleteHandsTheSelectedRowsToTheCaller(command: ListHost.Command) throws {
        let store = LibraryStore.preview()
        let host = ListHost(store: store)
        defer { host.close() }
        try host.select([1, 2])
        let selected = Set(store.tracks[1...2].map(\.id))
        #expect(host.settle { store.selection == selected })

        try host.perform(command)

        #expect(host.settle { !host.deleted.isEmpty }, "onDelete was not called")
        #expect(host.deleted == [selected])
    }

    /// Return plays the first of the selected rows, in the order of the list.
    @Test func returnPlaysTheFirstSelectedRow() throws {
        let store = LibraryStore.preview()
        let host = ListHost(store: store)
        defer { host.close() }
        try host.select([2, 1])
        #expect(host.settle { store.selection.count == 2 })

        try host.pressReturn()

        #expect(host.settle { !host.played.isEmpty }, "onPlay was not called")
        #expect(host.played == [store.tracks[1]])
    }

    /// The list does not decide what a missing file means: it hands the row over like any other, and whoever plays it
    /// tells the user.
    @Test func returnHandsOverAMissingRowToo() throws {
        let store = LibraryStore.preview(missing: [1])
        let host = ListHost(store: store)
        defer { host.close() }
        try host.select([1])
        #expect(host.settle { store.selection == [store.tracks[1].id] })

        try host.pressReturn()

        #expect(host.settle { !host.played.isEmpty }, "onPlay was not called")
        #expect(host.played == [store.tracks[1]])
    }

    // MARK: Selection

    @Test func theSelectionOfTheStoreAndOfTheTableFollowEachOther() throws {
        let store = LibraryStore.preview(selected: [1])
        let host = ListHost(store: store)
        defer { host.close() }
        let table = try #require(host.waitForTable(), "the list has no table with rows in it")
        #expect(host.settle { table.selectedRowIndexes == [1] }, "the selection the store began with did not show")

        store.selection = [store.tracks[3].id, store.tracks[0].id]
        #expect(host.settle { table.selectedRowIndexes == [0, 3] }, "the table did not follow the store")
        store.selection = []
        #expect(host.settle { table.selectedRowIndexes.isEmpty }, "the table did not follow the store")

        table.selectRowIndexes([1, 2], byExtendingSelection: false)
        #expect(host.settle { store.selection == Set(store.tracks[1...2].map(\.id)) }, "the store did not follow")
        table.selectAll(nil)
        #expect(host.settle { store.selection == Set(store.tracks.map(\.id)) }, "the store did not follow")
    }
}

/// The list in a window that is never shown, and a note of what it told its caller.
final class ListHost {
    let window: NSWindow
    private(set) var played: [Track] = []
    private(set) var deleted: [Set<Track.ID>] = []

    init(store: LibraryStore) {
        _ = NSApplication.shared
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 360),
            styleMask: [.titled],
            backing: .buffered,
            defer: false,
        )
        window.isReleasedWhenClosed = false  // ARC owns the window; AppKit must not release it a second time on close()
        window.appearance = NSAppearance(named: .darkAqua)
        let list = LibraryView(
            store: store,
            nowPlayingID: nil,
            isPlaying: false,
            onPlay: { [weak self] in self?.played.append($0) },
            onDelete: { [weak self] in self?.deleted.append($0) },
        ) { _ in EmptyView() }
        window.contentView = NSHostingView(rootView: list.frame(width: 400, height: 360))
    }

    func close() {
        window.close()
    }

    // MARK: Looking

    /// The table behind the list, once SwiftUI has made it; `nil` while the empty state shows.
    var table: NSTableView? {
        window.contentView.flatMap(Self.firstTable(in:))
    }

    private static func firstTable(in view: NSView) -> NSTableView? {
        if let table = view as? NSTableView {
            return table
        }
        return view.subviews.lazy.compactMap { firstTable(in: $0) }.first
    }

    /// Whether there is a table with its rows in it, and the system's highlight is off in it.
    var systemHighlightIsOff: Bool {
        guard let table, table.numberOfRows > 0 else { return false }
        return table.selectionHighlightStyle == .none
    }

    /// The table, once it holds any rows; `nil` if it does not within the limit.
    func waitForTable() -> NSTableView? {
        settle { (table?.numberOfRows ?? 0) > 0 } ? table : nil
    }

    // MARK: Doing

    /// Selects rows the way a click does: in the table, from where the store hears of it.
    func select(_ rows: IndexSet) throws {
        let table = try #require(waitForTable(), "the list has no table with rows in it")
        table.selectRowIndexes(rows, byExtendingSelection: false)
    }

    /// Return, handed to the table's own `keyDown(with:)` as the window would hand it, with the table in focus.
    func pressReturn() throws {
        let table = try #require(table, "the list has no table")
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                characters: "\r",
                charactersIgnoringModifiers: "\r",
                isARepeat: false,
                keyCode: 36,
            )
        )
        #expect(window.makeFirstResponder(table), "the table would not take the focus")
        table.keyDown(with: event)
    }

    /// The ways to ask for a delete.
    enum Command: CaseIterable {
        /// The Delete key.
        case deleteBackward
        /// The forward delete key.
        case deleteForward
        /// Edit > Delete.
        case delete

        fileprivate var selector: Selector {
            switch self {
            case .deleteBackward: #selector(NSResponder.deleteBackward(_:))
            case .deleteForward: #selector(NSResponder.deleteForward(_:))
            case .delete: #selector(NSText.delete(_:))
            }
        }
    }

    /// Sends the command to the table in focus, which passes it up the chain of responders as it does a key's command.
    /// SwiftUI hears which commands the focused view takes a turn of the run loop after the focus has moved, so this
    /// tries until a responder takes it; one that is not taken is not delivered, so it arrives once.
    func perform(_ command: Command) throws {
        let table = try #require(table, "the list has no table")
        #expect(window.makeFirstResponder(table), "the table would not take the focus")
        #expect(settle { table.tryToPerform(command.selector, with: nil) }, "no responder took \(command)")
    }

    // MARK: Waiting

    /// Lets the run loop turn until `condition` holds, because SwiftUI and AppKit finish what a test has just done over
    /// several turns of it. It waits for the condition, not for a length of time: a passing test takes as long as the
    /// work does, and the limit only keeps a broken list from hanging the run. Says whether the condition held.
    func settle(timeout: TimeInterval = 10, until condition: () -> Bool) -> Bool {
        let deadline = Date(timeIntervalSinceNow: timeout)
        while !condition() {
            guard Date() < deadline else { return false }
            window.contentView?.layoutSubtreeIfNeeded()
            RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
        return true
    }
}
