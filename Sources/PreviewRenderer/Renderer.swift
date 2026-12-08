import AppKit
import DesignSystem
import SwiftUI

/// Draws a scene into a PNG without putting anything on screen.
///
/// The view is hosted in a real `NSWindow` that is never ordered in, so AppKit-backed controls (`List`, `ScrollView`,
/// `Slider`, `Menu`) draw for real. `ImageRenderer` cannot do that, which is why it is not used here.
///
/// Known limit: an offscreen window is never the key window, so anything that depends on the window being active
/// renders in its inactive style. The accent-coloured selection of a `List` row is the usual victim: it renders grey.
enum Renderer {
    /// Pixels per point: a Retina display, whatever display this machine has.
    static let scale: CGFloat = 2

    /// How long to wait for the layout to stop changing before taking the last capture anyway.
    private static let settleLimit: TimeInterval = 3

    enum Failure: Error, CustomStringConvertible {
        case captureFailed
        case encodingFailed

        var description: String {
            switch self {
            case .captureFailed: "could not capture the view"
            case .encodingFailed: "could not encode the capture as PNG"
            }
        }
    }

    /// Gets the process ready to host windows: no Dock icon and no focus stolen, and the fonts registered before the
    /// first view exists (a font that is not registered yet silently renders as the system font).
    static func prepare() {
        NSApplication.shared.setActivationPolicy(.accessory)
        Fonts.registerIfNeeded()
    }

    /// The scene as PNG data, `scene.size` points at `scale` pixels per point, on `Theme.Palette.background`, in the
    /// dark appearance.
    static func png(of scene: PreviewScene) throws -> Data {
        let content = scene.view()
            .frame(width: scene.size.width, height: scene.size.height)
            // Without this the PNG has transparent areas, which viewers show as white.
            .background(Theme.Palette.background)
        let hosting = NSHostingView(rootView: content)
        hosting.frame = NSRect(origin: .zero, size: scene.size)

        let window = SnapshotWindow(
            contentRect: hosting.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
        )
        window.isReleasedWhenClosed = false  // ARC owns the window; AppKit must not release it a second time on close()
        // Forced, so a light-mode machine renders the same pixels as a dark-mode one.
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        defer { window.close() }

        let bitmap = try settledCapture(of: hosting, name: scene.name)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw Failure.encodingFailed }
        return png
    }

    /// SwiftUI and AppKit finish layout over several run-loop turns, so capture until two captures in a row are
    /// byte-identical. A scene that never settles (something animates) gets its last capture and a warning.
    private static func settledCapture(of view: NSView, name: String) throws -> NSBitmapImageRep {
        var previous: Data?
        let deadline = Date(timeIntervalSinceNow: settleLimit)
        while true {
            spinRunLoop(for: 0.05)
            view.layoutSubtreeIfNeeded()
            let bitmap = try capture(view)
            guard let pixels = bitmap.bitmapData else { throw Failure.captureFailed }
            let bytes = Data(bytes: pixels, count: bitmap.bytesPerRow * bitmap.pixelsHigh)
            if bytes == previous { return bitmap }
            if Date() >= deadline {
                let warning = "warning: \(name) did not settle within \(Int(settleLimit)) s; using the last capture\n"
                FileHandle.standardError.write(Data(warning.utf8))
                return bitmap
            }
            previous = bytes
        }
    }

    private static func capture(_ view: NSView) throws -> NSBitmapImageRep {
        let size = view.bounds.size
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(size.width * scale),
                pixelsHigh: Int(size.height * scale),
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0,
            )
        else { throw Failure.captureFailed }
        // The size is in points, so the PNG records `scale` times 72 dpi and viewers show it at the point size.
        bitmap.size = size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }

    private static func spinRunLoop(for seconds: TimeInterval) {
        let deadline = Date(timeIntervalSinceNow: seconds)
        while Date() < deadline {
            RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
    }
}

/// A window that reports the backing scale factor it was asked for instead of the one of the display.
///
/// A window that was never shown takes its scale from the display it would be on. On a 1x display SwiftUI then
/// rasterises at 1x and `cacheDisplay` merely upscales that: blurry, with the hairlines gone. Reporting 2 makes the
/// render a true 2x one, identical on every machine.
private final class SnapshotWindow: NSWindow {
    override var backingScaleFactor: CGFloat { Renderer.scale }
}
