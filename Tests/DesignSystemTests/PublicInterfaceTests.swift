import DesignSystem
import SwiftUI
import Testing

/// The part of the public interface that other modules build values with. This file imports the module without
/// `@testable`, so a declaration that is not `public` fails to compile here.
struct PublicInterfaceTests {
    @Test func aPixelCellCanBeBuiltFromOutsideTheModule() {
        let cell = PixelCell(column: 2, row: 1)
        #expect(cell.column == 2)
        #expect(cell.row == 1)
        #expect(PixelGlyphMath.cells(["...", ".X"]) == [PixelCell(column: 1, row: 1)])
    }

    @Test func theIdleRecordButtonKindIsPartOfTheInterface() {
        _ = CircleIconButton(systemImage: "circle.fill", label: "Record", kind: .recordingOutline) {}
    }

    @Test func aChoiceNoticeCanBeBuiltFromOutsideTheModule() {
        _ = ChoiceNotice(
            title: "Open MP3 files in Rokuon by default?",
            message: "Completely optional: Rokuon works the same either way. macOS may ask you to confirm.",
            primaryTitle: "Switch default",
            secondaryTitle: "Leave as is",
            onPrimary: {},
            onSecondary: {},
        )
    }
}
