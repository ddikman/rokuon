import SwiftUI

/// Every token and control of the design system on one page, for looking at in the preview renderer.
///
/// It is also the reference for how the pieces combine: a title strip like the app's, a lime label per section,
/// hairlines instead of cards. Hover, pressed and focus cannot be triggered in an offscreen render, so the controls
/// that have them are drawn in those states by hand next to the real ones.
public struct DesignSystemGallery: View {
    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            TitleStrip()
            Hairline()
            VStack(alignment: .leading, spacing: Theme.Spacing.xxl) {
                TwoColumns {
                    ColourSection()
                } trailing: {
                    TypeSection()
                }
                TwoColumns {
                    SpacingSection()
                } trailing: {
                    RadiusSection()
                }
                ButtonsSection()
                TwoColumns {
                    BarsColumn()
                } trailing: {
                    BlocksColumn()
                }
                TwoColumns {
                    EmptyStateSection()
                } trailing: {
                    InlineNoticeSection()
                }
            }
            .padding(Theme.Spacing.xxl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - Layout pieces

/// Two columns of equal width, top aligned.
private struct TwoColumns<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.xxl) {
            leading.frame(maxWidth: .infinity, alignment: .topLeading)
            trailing.frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

/// A lime label and what belongs under it.
private struct GallerySection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            SectionLabel(title)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A small muted line that says what a sample is.
private struct Caption: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text).rokuonText(.caption, color: Theme.Palette.textMuted)
    }
}

/// The strip across the top of the app's window, drawn once to show the brand mark: the block motif, `録音` and the
/// tracked label at the trailing edge, where the window's own buttons are not.
private struct TitleStrip: View {
    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Caption("Design system")
            Spacer()
            PixelGlyph(PixelArt.mark, cell: 5)
            Text("録音").rokuonText(.title)
            Text("Rokuon").rokuonText(.label, color: Theme.Palette.accent)
        }
        .padding(.horizontal, Theme.Spacing.xxl)
        .frame(height: 56)
    }
}

// MARK: - Tokens

private struct SpacingSection: View {
    private static let steps: [(name: String, value: CGFloat)] = [
        ("xxs", Theme.Spacing.xxs), ("xs", Theme.Spacing.xs), ("s", Theme.Spacing.s), ("m", Theme.Spacing.m),
        ("l", Theme.Spacing.l), ("xl", Theme.Spacing.xl), ("xxl", Theme.Spacing.xxl),
    ]

    var body: some View {
        GallerySection(title: "Spacing") {
            HStack(alignment: .bottom, spacing: Theme.Spacing.l) {
                ForEach(Self.steps, id: \.name) { step in
                    VStack(spacing: Theme.Spacing.xs) {
                        Rectangle()
                            .fill(Theme.Palette.textPrimary)
                            .frame(width: step.value, height: step.value)
                        VStack(spacing: 0) {
                            Caption(step.name)
                            Text("\(Int(step.value))").rokuonText(.caption, color: Theme.Palette.textDisabled)
                        }
                    }
                }
            }
        }
    }
}

private struct RadiusSection: View {
    private static let radii: [(name: String, value: CGFloat)] = [
        ("chip", Theme.Radius.chip), ("row", Theme.Radius.row), ("panel", Theme.Radius.panel),
    ]

    var body: some View {
        GallerySection(title: "Radius and motion") {
            HStack(alignment: .bottom, spacing: Theme.Spacing.l) {
                ForEach(Self.radii, id: \.name) { radius in
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        RoundedRectangle(cornerRadius: radius.value, style: .continuous)
                            .strokeBorder(Theme.Palette.hairline, lineWidth: 1)
                            .frame(width: 56, height: 40)
                        Caption("\(radius.name) \(Int(radius.value))")
                    }
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Capsule(style: .circular)
                        .strokeBorder(Theme.Palette.hairline, lineWidth: 1)
                        .frame(width: 56, height: 40)
                    Caption("capsule")
                }
            }
            Caption("Motion: \(Theme.Motion.quick) s quick, \(Theme.Motion.standard) s standard, ease-out")
        }
    }
}

private struct ColourSection: View {
    private static let tokens: [(name: String, color: Color)] = [
        ("background", Theme.Palette.background),
        ("surface", Theme.Palette.surface),
        ("surfaceRaised", Theme.Palette.surfaceRaised),
        ("hairline", Theme.Palette.hairline),
        ("textPrimary", Theme.Palette.textPrimary),
        ("textSecondary", Theme.Palette.textSecondary),
        ("textMuted", Theme.Palette.textMuted),
        ("textDisabled", Theme.Palette.textDisabled),
        ("accent", Theme.Palette.accent),
        ("onAccent", Theme.Palette.onAccent),
        ("recording", Theme.Palette.recording),
    ]

    var body: some View {
        GallerySection(title: "Colour") {
            Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.l, verticalSpacing: Theme.Spacing.m) {
                ForEach(Array(stride(from: 0, to: Self.tokens.count, by: 2)), id: \.self) { start in
                    GridRow {
                        Swatch(name: Self.tokens[start].name, color: Self.tokens[start].color)
                        if start + 1 < Self.tokens.count {
                            Swatch(name: Self.tokens[start + 1].name, color: Self.tokens[start + 1].color)
                        }
                    }
                }
            }
        }
    }
}

/// A colour chip with its token name and the hex value it really resolves to.
private struct Swatch: View {
    let name: String
    let color: Color
    @Environment(\.self) private var environment

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                .fill(color)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                        .strokeBorder(Theme.Palette.hairline, lineWidth: 1)
                )
                .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).rokuonText(.bodyStrong)
                Text(hex).rokuonText(.mono, color: Theme.Palette.textMuted)
            }
        }
    }

    private var hex: String {
        let resolved = color.resolve(in: environment)
        func byte(_ component: Float) -> Int { Int((min(max(component, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(resolved.red), byte(resolved.green), byte(resolved.blue))
    }
}

private struct TypeSection: View {
    private static let samples: [(style: RokuonTextStyle, name: String, text: String)] = [
        (.display, "display", "stole-money.mp3"),
        (.title, "title", "Nothing here yet"),
        (.body, "body", "Drop audio files here."),
        (.bodyStrong, "bodyStrong", "1001record261207193739.m4a"),
        (.caption, "caption", "MP3 · 44.1 kHz · Stereo"),
        (.label, "label", "Playlist"),
        (.mono, "mono", "0:12.4"),
        (.monoLarge, "monoLarge", "0:12.4"),
    ]

    var body: some View {
        GallerySection(title: "Type") {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                ForEach(Array(Self.samples.enumerated()), id: \.offset) { index, sample in
                    if index > 0 { Hairline() }
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.m) {
                        HStack(spacing: Theme.Spacing.xs) {
                            Caption(sample.name)
                            Text(sample.style.summary).rokuonText(.caption, color: Theme.Palette.textDisabled)
                        }
                        .frame(width: 136, alignment: .leading)
                        Text(sample.text)
                            .rokuonText(
                                sample.style,
                                color: sample.style == .label ? Theme.Palette.accent : Theme.Palette.textPrimary,
                            )
                            .lineLimit(1)
                    }
                }
            }
        }
    }
}

extension RokuonTextStyle {
    /// A short description of the style for the gallery, read from the same table the fonts are built from.
    fileprivate var summary: String {
        let face =
            switch self.face {
            case .poppins(.regular): "Regular"
            case .poppins(.medium): "Medium"
            case .poppins(.semibold): "SemiBold"
            case .monospaced: "Mono"
            }
        return "\(Int(size)) \(face)"
    }
}

// MARK: - Buttons

private struct ButtonsSection: View {
    private static let sizeRows: [(kind: CircleIconButton.Kind, symbol: String, label: String)] = [
        (.plain, "forward.fill", "Next"),
        (.accent, "play.fill", "Play"),
        (.recording, "stop.fill", "Stop"),
        (.recordingOutline, "circle.fill", "Record"),
    ]

    private let states: [(name: String, state: ControlState?)] = [
        ("Rest", nil), ("Hover", .hovered), ("Pressed", .pressed), ("Focus", .focused), ("Disabled", .disabled),
    ]

    var body: some View {
        GallerySection(title: "Buttons") {
            Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.xl, verticalSpacing: Theme.Spacing.l) {
                GridRow {
                    Color.clear.frame(width: 1, height: 1)
                    ForEach(states, id: \.name) { Caption($0.name) }
                }
                pillRow("Primary", kind: .primary, title: "Play", symbol: "play.fill")
                pillRow("Secondary", kind: .secondary, title: "Cancel", symbol: nil)
                pillRow("Recording", kind: .recording, title: "Stop", symbol: "stop.fill")
                circleRow("Round", kind: .plain, symbol: "forward.fill", label: "Next")
                circleRow("Round accent", kind: .accent, symbol: "play.fill", label: "Play")
                circleRow("Round recording", kind: .recording, symbol: "stop.fill", label: "Stop")
                circleRow("Round recording outline", kind: .recordingOutline, symbol: "circle.fill", label: "Record")
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                HStack(alignment: .bottom, spacing: Theme.Spacing.xl) {
                    ForEach(Self.sizeRows, id: \.symbol) { row in
                        HStack(alignment: .bottom, spacing: Theme.Spacing.m) {
                            ForEach([CircleIconButton.Size.small, .regular, .large], id: \.self) { size in
                                CircleIconButton(systemImage: row.symbol, label: row.label, size: size, kind: row.kind)
                                {}
                            }
                        }
                    }
                }
                Caption("small 28 · regular 36 · large 56 pt")
            }
        }
    }

    @ViewBuilder
    private func pillRow(_ name: String, kind: PillButton.Kind, title: String, symbol: String?) -> some View {
        GridRow {
            Caption(name)
            ForEach(states, id: \.name) { entry in
                if let state = entry.state, entry.name != "Disabled" {
                    PillButtonFace(kind: kind, state: state, isCompact: false) {
                        PillButtonLabel(title: title, systemImage: symbol)
                    }
                } else {
                    PillButton(title, systemImage: symbol, kind: kind) {}
                        .disabled(entry.state != nil)
                }
            }
        }
    }

    @ViewBuilder
    private func circleRow(_ name: String, kind: CircleIconButton.Kind, symbol: String, label: String) -> some View {
        GridRow {
            Caption(name)
            ForEach(states, id: \.name) { entry in
                if let state = entry.state, entry.name != "Disabled" {
                    CircleIconButtonFace(size: .regular, kind: kind, state: state) {
                        Image(systemName: symbol)
                    }
                } else {
                    CircleIconButton(systemImage: symbol, label: label, kind: kind) {}
                        .disabled(entry.state != nil)
                }
            }
        }
    }
}

// MARK: - Bars and meters

private struct BarsColumn: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxl) {
            GallerySection(title: "Scrub bar") {
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    ForEach([0.0, 0.4, 1.0], id: \.self) { progress in
                        VStack(alignment: .leading, spacing: 0) {
                            ScrubBar(progress: progress, valueText: nil) { _ in }
                            Caption("progress \(progress)")
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ScrubBarTrack(fraction: 0.4, isActive: true, isFocused: true)
                            .frame(height: ScrubBarTrack.height)
                        Caption("hover and keyboard focus")
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ScrubBar(progress: 0.4, valueText: nil) { _ in }
                            .disabled(true)
                        Caption("disabled")
                    }
                }
            }
            GallerySection(title: "Block meter") {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    ForEach([Float(0), 0.3, 0.7, 1], id: \.self) { level in
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            BlockMeter(level: level)
                            Caption("level \(level)")
                        }
                    }
                }
            }
            GallerySection(title: "Progress") {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    ForEach([0.0, 0.4, 1.0], id: \.self) { fraction in
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            ProgressCapsule(fraction: fraction)
                            Caption("fraction \(fraction)")
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Pixel blocks, labels and rules

private struct BlocksColumn: View {
    private static let rules: [(name: String, rows: [String])] = [
        ("block", ["X"]),
        ("merge", ["XX"]),
        ("inner corner", ["XX", "X."]),
        ("neck", ["X.", ".X"]),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxl) {
            GallerySection(title: "Pixel blocks") {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    PixelGlyph(PixelArt.emptyState, cell: 12)
                    HStack(alignment: .bottom, spacing: Theme.Spacing.xl) {
                        ForEach(Self.rules, id: \.name) { rule in
                            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                                PixelGlyph(rule.rows, cell: 14)
                                Caption(rule.name)
                            }
                        }
                    }
                    HStack(alignment: .center, spacing: Theme.Spacing.l) {
                        PixelGlyph(PixelArt.mark, cell: 10)
                        Caption("brand mark")
                    }
                }
            }
            GallerySection(title: "Labels and chips") {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    HStack(spacing: Theme.Spacing.xl) {
                        SectionLabel("Playlist")
                        SectionLabel("Recording")
                    }
                    HStack(spacing: Theme.Spacing.s) {
                        Chip("MP3")
                        Chip("44.1 kHz")
                        Chip("Stereo")
                    }
                }
            }
            GallerySection(title: "Hairline and grid") {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Hairline()
                        Caption("hairline, 1 pt")
                    }
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        GridBackground()
                            .frame(height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
                                    .strokeBorder(Theme.Palette.hairline, lineWidth: 1)
                            )
                        Caption("grid, behind the header only")
                    }
                }
            }
            GallerySection(title: "Playing indicator") {
                HStack(alignment: .bottom, spacing: Theme.Spacing.xl) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        PlayingIndicator(isAnimating: false)
                        Caption("paused")
                    }
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        PlayingIndicator(isAnimating: true, frozenAt: 0.45)
                        Caption("playing")
                    }
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        PlayingIndicator(isAnimating: true, frozenAt: 1.1)
                        Caption("playing, later")
                    }
                }
            }
        }
    }
}

// MARK: - Empty state and notices

private struct EmptyStateSection: View {
    var body: some View {
        GallerySection(title: "Empty state") {
            EmptyState(title: "Nothing here yet", message: "Drop audio files here, or press Record.")
                .frame(height: 232)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
                        .strokeBorder(Theme.Palette.hairline, lineWidth: 1)
                )
        }
    }
}

private struct InlineNoticeSection: View {
    var body: some View {
        GallerySection(title: "Inline notice") {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                InlineNotice("1 file couldn't be opened")
                InlineNotice("Converted 5 files", actionTitle: "Show in Finder") {}
                InlineNotice(
                    "Rokuon needs microphone access to record.",
                    actionTitle: "Open System Settings",
                ) {}
                ChoiceNotice(
                    title: "Open MP3 files in Rokuon by default?",
                    message: "Completely optional: Rokuon works the same either way. macOS may ask you to confirm.",
                    primaryTitle: "Switch default",
                    secondaryTitle: "Leave as is",
                    onPrimary: {},
                    onSecondary: {},
                )
            }
        }
    }
}
