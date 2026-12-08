// Generates the Rokuon app icon: the ten PNG sizes macOS asks for, and the Contents.json that names them.
//
//     swift scripts/generate-app-icon.swift [output-directory]
//
// With no argument the files go to App/Assets.xcassets/AppIcon.appiconset, found relative to this script, so the
// command works from any directory (`make icon` runs it from the repository root).
//
// Every size is drawn from the same geometry with Core Graphics at its own pixel size, not scaled down from the
// 1024 px one, so the small sizes stay crisp. The output is the same on every run: nothing in it depends on the clock
// or on chance.
//
// The look follows the app: a near-black tile with a thin edge, and bars with the rounded corners of the app's pixel
// blobs. The colours are the DesignSystem tokens `background`, `hairline`, `textPrimary` and `accent`, which a script
// cannot import.
//
// The bars are an audio waveform: seven of uneven height, each centred on the middle of the tile so that it reaches
// as far above it as below. That centring is what makes them read as sound; bars standing on one baseline read as a
// chart. The first three are lime and the rest white, the way the scrub bar fills the part of a track that has
// played, so the accent shows how far playback has got instead of standing apart from the waveform.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Design

/// An sRGB colour written as a hex number, the way the DesignSystem tokens are.
struct HexColor: Sendable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat

    init(_ hex: UInt32) {
        red = CGFloat((hex >> 16) & 0xFF) / 255
        green = CGFloat((hex >> 8) & 0xFF) / 255
        blue = CGFloat(hex & 0xFF) / 255
    }

    var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }
}

/// Everything that decides how the icon looks. All lengths are in points of a 1024 x 1024 canvas.
enum Design {
    static let canvas: CGFloat = 1024

    /// The standard macOS icon tile: 824 points square and centred, which leaves the margin the system expects.
    static let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    static let tileRadius: CGFloat = 185
    /// How far the corner curve is smoothed into the straight edges; 0.6 is the value iOS and macOS icons use.
    static let tileSmoothing: CGFloat = 0.6
    /// Wide enough to still read as a thin edge at 128 px, where one canvas point is an eighth of a pixel.
    static let edgeWidth: CGFloat = 6

    static let tileColor = HexColor(0x0A0A04)
    static let edgeColor = HexColor(0x43423B)
    static let barColor = HexColor(0xFFFFFF)
    static let playedBarColor = HexColor(0xBAEE2B)

    /// The width of one bar and of the gap between two. At 32 px, where one pixel is 32 points, a bar is two whole
    /// pixels and a gap one.
    static let barWidth: CGFloat = 64
    static let gap: CGFloat = 32
    /// The corner radius as a fraction of a bar's width, the same as the app's pixel blobs. Fully round ends would
    /// look like any waveform symbol, and at 32 px they fade to grey where each bar ends.
    static let cornerRatio: CGFloat = 0.25
    /// How tall each bar is, from left to right: a rise, a dip, a taller peak and a fall. Uneven, as speech and music
    /// are; an even slope would read as a level meter again.
    ///
    /// Each height is a whole multiple of 64 points, so the half above the middle and the half below both end on a
    /// whole pixel at 32 px.
    static let barHeights: [CGFloat] = [128, 320, 512, 384, 576, 320, 192]
    /// How many bars, counted from the left, have played and are lime.
    static let playedBars = 3

    /// The middle of the canvas, which the waveform is centred on both ways. Seven bars and six gaps are 640 points
    /// wide, so the art runs from 192 to 832 and every bar edge lands on a whole pixel at 32 px.
    static let center = CGPoint(x: 512, y: 512)
}

// MARK: - Shapes

enum Shapes {
    /// A rounded rectangle with continuous corners, the shape of a macOS icon tile.
    ///
    /// A plain circular corner jumps from no curvature to full curvature where it meets the edge, which shows as a
    /// flat spot. A continuous corner eases in: a cubic that leaves the edge, a short circular arc, and a mirrored
    /// cubic. This is the construction that iOS and Figma call corner smoothing.
    static func continuousRoundedRect(_ rect: CGRect, radius: CGFloat, smoothing: CGFloat) -> CGPath {
        // How far the curve reaches along each of the two edges that meet at a corner.
        let reach = (1 + smoothing) * radius
        // The circular arc in the middle of the corner shrinks as the smoothing grows.
        let arcAngle = (CGFloat.pi / 2) * (1 - smoothing)
        // The arc's chord runs along the diagonal of the corner, so its two ends are this far from each other
        // along each edge.
        let arcSide = sin(arcAngle / 2) * radius * 2.0.squareRoot()
        // The cubics lean away from the edge by this angle, which is the angle the arc starts at.
        let lean = (CGFloat.pi / 4) * smoothing
        let c = radius * tan(lean / 2) * cos(lean)
        let d = c * tan(lean)
        let b = (reach - arcSide - c - d) / 3
        let a = 2 * b
        // A cubic Bezier approximates a circular arc with handles of this length.
        let handle = 4 / 3 * tan(arcAngle / 4) * radius

        let path = CGMutablePath()
        // The corners clockwise from the top right. `into` is the direction the outline arrives in and `out` the one
        // it leaves in, so one description serves all four corners.
        let corners: [(vertex: CGPoint, into: CGVector, out: CGVector)] = [
            (CGPoint(x: rect.maxX, y: rect.minY), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1)),
            (CGPoint(x: rect.maxX, y: rect.maxY), CGVector(dx: 0, dy: 1), CGVector(dx: -1, dy: 0)),
            (CGPoint(x: rect.minX, y: rect.maxY), CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: -1)),
            (CGPoint(x: rect.minX, y: rect.minY), CGVector(dx: 0, dy: -1), CGVector(dx: 1, dy: 0)),
        ]
        for (index, corner) in corners.enumerated() {
            let start = CGPoint(
                x: corner.vertex.x - corner.into.dx * reach,
                y: corner.vertex.y - corner.into.dy * reach,
            )
            // A point `along` the incoming edge and `across` it, measured from where the corner's curve starts.
            func at(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
                CGPoint(
                    x: start.x + corner.into.dx * along + corner.out.dx * across,
                    y: start.y + corner.into.dy * along + corner.out.dy * across,
                )
            }
            if index == 0 {
                path.move(to: start)
            } else {
                path.addLine(to: start)
            }
            path.addCurve(to: at(a + b + c, d), control1: at(a, 0), control2: at(a + b, 0))
            path.addCurve(
                to: at(a + b + c + arcSide, d + arcSide),
                control1: at(a + b + c + handle * cos(lean), d + handle * sin(lean)),
                control2: at(a + b + c + arcSide - handle * sin(lean), d + arcSide - handle * cos(lean)),
            )
            path.addCurve(
                to: at(reach, reach),
                control1: at(reach, d + arcSide + c),
                control2: at(reach, d + arcSide + b + c),
            )
        }
        path.closeSubpath()
        return path
    }

    /// The waveform's bars that have played, or the ones that have not. Each entry of `Design.barHeights` is one
    /// rounded rectangle centred on `Design.center.y`, and the row of them is centred on `Design.center.x`.
    static func bars(played: Bool) -> CGPath {
        let path = CGMutablePath()
        let count = CGFloat(Design.barHeights.count)
        let left = Design.center.x - (count * Design.barWidth + (count - 1) * Design.gap) / 2
        let radius = Design.barWidth * Design.cornerRatio
        for (index, height) in Design.barHeights.enumerated() where (index < Design.playedBars) == played {
            path.addRoundedRect(
                in: CGRect(
                    x: left + CGFloat(index) * (Design.barWidth + Design.gap),
                    y: Design.center.y - height / 2,
                    width: Design.barWidth,
                    height: height,
                ),
                cornerWidth: radius,
                cornerHeight: radius,
            )
        }
        return path
    }
}

// MARK: - Drawing

/// Why the icon could not be written.
enum IconError: Error, CustomStringConvertible {
    case usage
    case noContext(pixels: Int)
    case noImage(pixels: Int)
    case cannotWrite(URL)

    var description: String {
        switch self {
        case .usage:
            "usage: swift scripts/generate-app-icon.swift [output-directory]"
        case .noContext(let pixels):
            "could not create a \(pixels) x \(pixels) bitmap to draw in"
        case .noImage(let pixels):
            "could not read back the \(pixels) x \(pixels) drawing"
        case .cannotWrite(let url):
            "could not write \(url.path)"
        }
    }
}

enum Icon {
    /// Draws the icon at `pixels` x `pixels`, in sRGB, on a transparent background.
    static func render(pixels: Int) throws -> CGImage {
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil,
                width: pixels,
                height: pixels,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
            )
        else {
            throw IconError.noContext(pixels: pixels)
        }
        // Draw in canvas points with the origin at the top left, as the shapes are written.
        let scale = CGFloat(pixels) / Design.canvas
        context.translateBy(x: 0, y: CGFloat(pixels))
        context.scaleBy(x: scale, y: -scale)
        context.setShouldAntialias(true)

        context.addPath(
            Shapes.continuousRoundedRect(Design.tile, radius: Design.tileRadius, smoothing: Design.tileSmoothing)
        )
        context.setFillColor(Design.tileColor.cgColor)
        context.fillPath()

        // The edge sits just inside the tile, so its outer side is the tile's outline.
        let inset = Design.edgeWidth / 2
        context.addPath(
            Shapes.continuousRoundedRect(
                Design.tile.insetBy(dx: inset, dy: inset),
                radius: Design.tileRadius - inset,
                smoothing: Design.tileSmoothing,
            )
        )
        context.setStrokeColor(Design.edgeColor.cgColor)
        context.setLineWidth(Design.edgeWidth)
        context.strokePath()

        context.addPath(Shapes.bars(played: true))
        context.setFillColor(Design.playedBarColor.cgColor)
        context.fillPath()

        context.addPath(Shapes.bars(played: false))
        context.setFillColor(Design.barColor.cgColor)
        context.fillPath()

        guard let image = context.makeImage() else {
            throw IconError.noImage(pixels: pixels)
        }
        return image
    }
}

// MARK: - Output

/// One file of the icon set: the point size and scale it is named for, and so the pixel size it has.
struct IconFile {
    let points: Int
    let scale: Int

    var pixels: Int { points * scale }
    var name: String { scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@\(scale)x.png" }
}

enum IconSet {
    /// What macOS asks of an app icon: five sizes, each at 1x and 2x.
    static let files = [16, 32, 128, 256, 512]
        .flatMap { points in
            [IconFile(points: points, scale: 1), IconFile(points: points, scale: 2)]
        }

    /// The asset catalog's Contents.json, laid out as Xcode writes it.
    static var contentsJSON: String {
        let images = files.map { file in
            "    { \"filename\" : \"\(file.name)\", \"idiom\" : \"mac\", \"scale\" : \"\(file.scale)x\", "
                + "\"size\" : \"\(file.points)x\(file.points)\" }"
        }
        return """
            {
              "images" : [
            \(images.joined(separator: ",\n"))
              ],
              "info" : {
                "author" : "xcode",
                "version" : 1
              }
            }

            """
    }

    static func writePNG(_ image: CGImage, to url: URL) throws {
        guard
            let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else {
            throw IconError.cannotWrite(url)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw IconError.cannotWrite(url)
        }
    }

    /// Writes every file and the Contents.json into `directory`, which is created when it does not exist.
    static func write(into directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Files that share a pixel size share a drawing: 16@2x and 32 are both 32 px.
        var images: [Int: CGImage] = [:]
        for file in files {
            let image: CGImage
            if let drawn = images[file.pixels] {
                image = drawn
            } else {
                image = try Icon.render(pixels: file.pixels)
                images[file.pixels] = image
            }
            try writePNG(image, to: directory.appendingPathComponent(file.name))
            print("wrote \(file.name) (\(file.pixels) px)")
        }
        let contents = directory.appendingPathComponent("Contents.json")
        do {
            try contentsJSON.write(to: contents, atomically: true, encoding: .utf8)
        } catch {
            throw IconError.cannotWrite(contents)
        }
        print("wrote Contents.json")
    }

    /// `App/Assets.xcassets/AppIcon.appiconset` in the repository this script lives in (`scripts/` is one level down).
    static var defaultDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("App/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
    }
}

// MARK: - Main

do {
    let arguments = Array(CommandLine.arguments.dropFirst())
    guard arguments.count <= 1 else { throw IconError.usage }
    let directory = arguments.first.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? IconSet.defaultDirectory
    try IconSet.write(into: directory)
} catch {
    // IconError words its own messages. Any other error is a system error, whose localizedDescription is a sentence
    // where printing it as it is would dump the whole NSError.
    let message = (error as? IconError)?.description ?? error.localizedDescription
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}
