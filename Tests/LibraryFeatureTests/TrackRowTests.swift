import Testing

@testable import LibraryFeature

/// What shows behind a row. Hovering cannot be rendered offscreen, so the choice is a pure function and is pinned here.
struct TrackRowTests {
    @Test func aRowAtRestShowsNothing() {
        #expect(TrackRow.backdrop(isSelected: false, isHovered: false) == .rest)
    }

    @Test func theRowUnderThePointerShowsTheSurface() {
        #expect(TrackRow.backdrop(isSelected: false, isHovered: true) == .hovered)
    }

    @Test func aSelectedRowIsRaised() {
        #expect(TrackRow.backdrop(isSelected: true, isHovered: false) == .selected)
    }

    @Test func aSelectedRowStaysRaisedUnderThePointer() {
        #expect(TrackRow.backdrop(isSelected: true, isHovered: true) == .selected)
    }
}
