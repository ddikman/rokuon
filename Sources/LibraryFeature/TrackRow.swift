import DesignSystem
import RokuonCore
import SwiftUI

/// One row of the list: the playing marker or the row's place in the order, the file's name and its length.
///
/// A selected row is drawn here, in its own background, and never by the list: the list's own highlight is switched
/// off (see `LibraryView`) because it would be the system accent colour, with white text, and a different grey when
/// the window is not in front.
struct TrackRow: View {
    let track: Track
    /// The row's place in the list, counting from 1.
    let position: Int
    /// Whether this is the track the player has loaded, whether it is playing or paused.
    let isNowPlaying: Bool
    /// Whether the player is running. The marker of the now-playing row only moves then.
    let isPlaying: Bool
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.m) {
            marker
                .frame(width: Self.markerWidth, alignment: .leading)
            Text(track.displayName)
                .rokuonText(.body, color: nameColor)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(durationText)
                .rokuonText(.mono, color: detailColor)
                .lineLimit(1)
        }
        .padding(.horizontal, Theme.Spacing.s)
        .frame(height: Self.height)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                .fill(isSelected ? Theme.Palette.surfaceRaised : Color.clear)
        )
        .help(track.isMissing ? "File not found" : "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
    }

    /// How tall every row is. The list guesses the height of the rows it has not drawn yet; when the guess is this
    /// height, which `LibraryView` gives it, scrolling to a row far down the list lands on that row.
    static let height: CGFloat = 36

    /// Room for a three-digit position, so the names line up down the list.
    private static let markerWidth: CGFloat = 28

    @ViewBuilder private var marker: some View {
        if isNowPlaying {
            PlayingIndicator(isAnimating: isPlaying)
        } else {
            Text("\(position)")
                .rokuonText(.mono, color: detailColor)
                .lineLimit(1)
        }
    }

    private var nameColor: Color {
        track.isMissing ? Theme.Palette.textDisabled : Theme.Palette.textPrimary
    }

    private var detailColor: Color {
        track.isMissing ? Theme.Palette.textDisabled : Theme.Palette.textMuted
    }

    private var durationText: String {
        track.duration.map(TimeFormat.clock) ?? "–:––"
    }

    /// What VoiceOver reads: `stole-money.mp3, 0:13`, then `playing` or `paused` and `file not found` when they apply.
    private var accessibilityDescription: String {
        var description = "\(track.displayName), \(track.duration.map(TimeFormat.clock) ?? "unknown length")"
        if isNowPlaying {
            description += isPlaying ? ", playing" : ", paused"
        }
        if track.isMissing {
            description += ", file not found"
        }
        return description
    }
}
