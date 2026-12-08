import CoreText
import Foundation
import SwiftUI
import os

/// The bundled Poppins faces (SIL OFL 1.1, licence in `Resources/Fonts/OFL.txt`).
nonisolated enum PoppinsWeight: String, CaseIterable, Sendable {
    case regular = "Poppins-Regular"
    case medium = "Poppins-Medium"
    case semibold = "Poppins-SemiBold"

    /// The PostScript name, which is what `Font.custom` and `NSFont(name:size:)` look a face up by.
    var postScriptName: String { rawValue }

    /// The system weight that stands in for this face when Poppins is unavailable.
    var systemWeight: Font.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        }
    }
}

/// Registers the bundled fonts and hands out the Poppins faces.
public enum Fonts {
    private static let logger = Logger(subsystem: "se.greycastle.rokuon", category: "DesignSystem")

    /// Registers the bundled Poppins weights for this process, so `Font.rokuon(_:)` can use them.
    ///
    /// Safe to call as often as you like: the work happens once. Call it before the first view is created, because a
    /// font that is not registered yet silently renders as the system font. If a font file is missing or cannot be
    /// registered, the problem is logged and every text style falls back to the system font.
    public static func registerIfNeeded() {
        _ = poppinsIsAvailable
    }

    /// Whether all three Poppins weights can be used. Evaluated once, on first use, which is what registers them.
    static let poppinsIsAvailable: Bool = registerPoppins()

    /// A Poppins face at a fixed size, or the system font in the same weight when Poppins is unavailable.
    static func poppins(_ weight: PoppinsWeight, size: CGFloat) -> Font {
        if poppinsIsAvailable {
            .custom(weight.postScriptName, fixedSize: size)
        } else {
            .system(size: size, weight: weight.systemWeight)
        }
    }

    /// Where the bundled file of a face is, or `nil` when the bundle does not have it.
    static func bundledURL(for weight: PoppinsWeight) -> URL? {
        Bundle.module.url(forResource: weight.rawValue, withExtension: "ttf", subdirectory: "Fonts")
    }

    private static func registerPoppins() -> Bool {
        var allAvailable = true
        for weight in PoppinsWeight.allCases {
            guard let url = bundledURL(for: weight) else {
                logger.error("Font file \(weight.rawValue, privacy: .public).ttf is missing; using the system font")
                allAvailable = false
                continue
            }
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                // "Already registered" is fine, and a face that is installed on the system works too. Whether the face
                // can be used is decided below, so the error is only a log line.
                let message = error?.takeRetainedValue().localizedDescription ?? "unknown error"
                logger.notice("Registering \(weight.rawValue, privacy: .public) failed: \(message, privacy: .public)")
            }
            if !canResolve(weight) {
                logger.error("\(weight.rawValue, privacy: .public) is not available; using the system font")
                allAvailable = false
            }
        }
        return allAvailable
    }

    /// A name that CoreText does not know silently resolves to a fallback face, so compare the PostScript name.
    private static func canResolve(_ weight: PoppinsWeight) -> Bool {
        let font = CTFontCreateWithName(weight.postScriptName as CFString, 12, nil)
        return CTFontCopyPostScriptName(font) as String == weight.postScriptName
    }
}
