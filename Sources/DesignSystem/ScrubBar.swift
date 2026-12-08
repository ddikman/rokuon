import SwiftUI

/// The pure part of the scrub bar: turning a pointer position into a position in the track.
public nonisolated enum ScrubMath {
    /// Where an x position falls in a track `width` points wide, from 0 (the start) to 1 (the end).
    /// A position outside the track is clamped to the nearest end, and a track without width is at 0.
    public static func fraction(forX x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        let fraction = Double(x / width)
        guard !fraction.isNaN else { return 0 }
        return min(max(fraction, 0), 1)
    }
}

/// What a drag across the bar means: the thumb follows it while it lasts and the seek happens when it ends. A disabled
/// bar ignores it, so it never moves its thumb and never seeks, even when it is disabled in the middle of a drag.
struct ScrubDrag: Equatable {
    /// Where the drag has the thumb, from 0 to 1, or `nil` when nobody is dragging.
    private(set) var fraction: Double?

    mutating func changed(toX x: CGFloat, width: CGFloat, isEnabled: Bool) {
        fraction = isEnabled ? ScrubBarTrack.fraction(atX: x, width: width) : nil
    }

    /// Ends the drag and says where to seek, or `nil` when there is nothing to seek to.
    mutating func ended(atX x: CGFloat, width: CGFloat, isEnabled: Bool) -> Double? {
        fraction = nil
        return isEnabled ? ScrubBarTrack.fraction(atX: x, width: width) : nil
    }
}

/// A capsule scrub bar with a round thumb, for seeking through a track.
///
/// It shows `progress` (0 to 1). While it is being dragged it shows the drag position instead and the model hears
/// nothing, then `onSeek` gets the fraction where the drag ended. A plain click seeks too. With the keyboard, the left
/// and right arrows seek by 5 %, and VoiceOver can adjust it by the same step.
public struct ScrubBar: View {
    /// How far the arrow keys and VoiceOver's adjust actions seek, as a fraction of the track.
    private static let step = 0.05

    private let progress: Double
    private let valueText: String?
    private let onSeek: (Double) -> Void
    @State private var drag = ScrubDrag()
    @State private var isHovered = false
    @FocusState private var isFocused: Bool
    @Environment(\.isEnabled) private var isEnabled

    public init(progress: Double, valueText: String? = nil, onSeek: @escaping (Double) -> Void) {
        self.progress = progress
        self.valueText = valueText
        self.onSeek = onSeek
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrubBarTrack(
                fraction: drag.fraction ?? progress,
                isActive: isHovered || drag.fraction != nil,
                isFocused: isFocused && isEnabled,
                isEnabled: isEnabled,
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        drag.changed(toX: value.location.x, width: proxy.size.width, isEnabled: isEnabled)
                    }
                    .onEnded { value in
                        let target = drag.ended(atX: value.location.x, width: proxy.size.width, isEnabled: isEnabled)
                        if let target { onSeek(target) }
                    }
            )
        }
        .frame(height: ScrubBarTrack.height)
        .onHover { isHovered = $0 }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) {
            seek(by: -Self.step)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            seek(by: Self.step)
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Position")
        .accessibilityValue(valueText ?? "\(Int((min(max(progress, 0), 1) * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: seek(by: Self.step)
            case .decrement: seek(by: -Self.step)
            @unknown default: break
            }
        }
    }

    private func seek(by delta: Double) {
        guard isEnabled else { return }
        onSeek(min(max(progress + delta, 0), 1))
    }
}

/// What the scrub bar looks like at a given position. Separate from the bar so the gallery can show its states.
struct ScrubBarTrack: View {
    /// The height of the whole bar, which is also its hit area.
    static let height: CGFloat = 24
    private static let trackHeight: CGFloat = Theme.Spacing.xs
    private static let thumbDiameter: CGFloat = Theme.Spacing.m

    let fraction: Double
    /// The thumb grows a little while the pointer is over the bar or is dragging it.
    var isActive = false
    var isFocused = false
    var isEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The position in the track under an x coordinate. The thumb's centre travels from half a thumb in from the
    /// start to half a thumb in from the end, so the thumb never leaves the bar.
    static func fraction(atX x: CGFloat, width: CGFloat) -> Double {
        ScrubMath.fraction(forX: x - thumbDiameter / 2, width: width - thumbDiameter)
    }

    var body: some View {
        let shown = min(max(fraction, 0), 1)
        GeometryReader { proxy in
            let travel = max(proxy.size.width - Self.thumbDiameter, 0)
            let thumbCentre = Self.thumbDiameter / 2 + shown * travel
            ZStack(alignment: .leading) {
                Capsule(style: .circular)
                    .fill(Theme.Palette.hairline)
                    .frame(height: Self.trackHeight)
                Capsule(style: .circular)
                    .fill(isEnabled ? Theme.Palette.accent : Theme.Palette.textDisabled)
                    .frame(width: thumbCentre, height: Self.trackHeight)
                Circle()
                    .fill(isEnabled ? Theme.Palette.textPrimary : Theme.Palette.textDisabled)
                    .frame(width: Self.thumbDiameter, height: Self.thumbDiameter)
                    .scaleEffect(isActive && isEnabled ? 1.25 : 1)
                    .offset(x: thumbCentre - Self.thumbDiameter / 2)
                if isFocused {
                    FocusRing(shape: Capsule(style: .circular))
                        .frame(height: Self.thumbDiameter)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: Theme.Motion.quick), value: isActive)
    }
}
