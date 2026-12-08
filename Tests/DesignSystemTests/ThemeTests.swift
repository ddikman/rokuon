import SwiftUI
import Testing

@testable import DesignSystem

struct ThemeTests {
    /// Resolves a colour the way SwiftUI does at draw time and returns its gamma-encoded sRGB bytes as `0xRRGGBB`.
    private func hex(of color: Color) -> UInt32 {
        let resolved = color.resolve(in: EnvironmentValues())
        func byte(_ component: Float) -> UInt32 { UInt32((component * 255).rounded()) }
        return byte(resolved.red) << 16 | byte(resolved.green) << 8 | byte(resolved.blue)
    }

    @Test func hexColourComponents() {
        let resolved = Color(hex: 0xBAEE2B).resolve(in: EnvironmentValues())
        #expect(abs(resolved.red - 186.0 / 255.0) < 0.002)
        #expect(abs(resolved.green - 238.0 / 255.0) < 0.002)
        #expect(abs(resolved.blue - 43.0 / 255.0) < 0.002)
        #expect(resolved.opacity == 1)
    }

    /// Every token of spec section 4.1, by name, so a change to a value has to change this table as well.
    @Test func paletteMatchesSpec() {
        let spec: [(name: String, color: Color, hex: UInt32)] = [
            ("background", Theme.Palette.background, 0x0A0A04),
            ("surface", Theme.Palette.surface, 0x14140E),
            ("surfaceRaised", Theme.Palette.surfaceRaised, 0x1C1C15),
            ("hairline", Theme.Palette.hairline, 0x43423B),
            ("textPrimary", Theme.Palette.textPrimary, 0xFFFFFF),
            ("textSecondary", Theme.Palette.textSecondary, 0xE0E0DE),
            ("textMuted", Theme.Palette.textMuted, 0x91918D),
            ("textDisabled", Theme.Palette.textDisabled, 0x6C6A61),
            ("accent", Theme.Palette.accent, 0xBAEE2B),
            ("onAccent", Theme.Palette.onAccent, 0x0A0A04),
            ("recording", Theme.Palette.recording, 0xFF5C4D),
        ]
        for token in spec {
            #expect(
                hex(of: token.color) == token.hex,
                "\(token.name) should be #\(String(token.hex, radix: 16, uppercase: true))",
            )
        }
    }

    @Test func scalesMatchSpec() {
        #expect(
            [
                Theme.Spacing.xxs, Theme.Spacing.xs, Theme.Spacing.s, Theme.Spacing.m,
                Theme.Spacing.l, Theme.Spacing.xl, Theme.Spacing.xxl,
            ] == [2, 4, 8, 12, 16, 24, 32]
        )
        #expect([Theme.Radius.chip, Theme.Radius.row, Theme.Radius.panel] == [6, 10, 16])
        #expect([Theme.Motion.quick, Theme.Motion.standard] == [0.15, 0.25])
    }
}
