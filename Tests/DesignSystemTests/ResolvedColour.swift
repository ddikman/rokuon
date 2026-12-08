import SwiftUI

@testable import DesignSystem

/// A colour as SwiftUI resolves it at draw time: its gamma-encoded sRGB bytes as `0xRRGGBB`, and its opacity.
struct ResolvedColour: Equatable {
    let red: UInt32
    let green: UInt32
    let blue: UInt32
    let opacity: Float

    init(_ color: Color) {
        let resolved = color.resolve(in: EnvironmentValues())
        func byte(_ component: Float) -> UInt32 { UInt32((min(max(component, 0), 1) * 255).rounded()) }
        red = byte(resolved.red)
        green = byte(resolved.green)
        blue = byte(resolved.blue)
        opacity = resolved.opacity
    }

    /// `0xRRGGBB`.
    var hex: UInt32 { red << 16 | green << 8 | blue }

    /// The sum of the three channels, enough to say which of two colours is the lighter.
    var brightness: UInt32 { red + green + blue }
}
