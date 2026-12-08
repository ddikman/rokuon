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
// The look follows the app: a near-black tile with a thin edge, white blocks with the rounded corners of the app's
// pixel blobs, and one lime dot. The colours are the DesignSystem tokens `background`, `hairline`, `textPrimary` and
// `accent`, which a script cannot import.
//
// The blocks stand in four columns that rise by one block each: level bars, with the lime dot where the first bars
// leave room for it, like the recording light of a recorder. The bars are kept apart by a narrow gap instead of
// merging into one staircase blob, because merged they read as stairs and not as a level meter.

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
    static let dotColor = HexColor(0xBAEE2B)

    /// The side of one block, which is also the width of a bar. At 32 px, where one pixel is 32 points, a block is
    /// four whole pixels and the gap between bars one.
    static let block: CGFloat = 128
    static let gap: CGFloat = 32
    /// The corner radius as a fraction of a block, the same as the app's pixel blobs.
    static let cornerRatio: CGFloat = 0.25
    /// How many blocks tall each bar is, from left to right. A bar is a stack of blocks, which the rules of the app's
    /// pixel blobs merge into one rounded rectangle, so each is drawn as a rounded rectangle.
    static let barHeights = [1, 2, 3, 4]

    /// The top left corner of the art, and the diameter of the record dot that sits there.
    ///
    /// These land every block edge on a whole pixel at 32 px. Centring the art exactly would put them on half pixels
    /// and blur every bar there. The tall bar on the right is heavier than the dot on the left, so a little to the
    /// left is also where the art looks centred.
    static let artOrigin = CGPoint(x: 192, y: 256)
    static let dotDiameter: CGFloat = 224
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

    /// The rising bars: one rounded rectangle per entry of `Design.barHeights`, all standing on one baseline.
    static func bars() -> CGPath {
        let path = CGMutablePath()
        let tallest = CGFloat(Design.barHeights.max() ?? 0) * Design.block
        let baseline = Design.artOrigin.y + tallest
        let radius = Design.block * Design.cornerRatio
        for (index, blocks) in Design.barHeights.enumerated() {
            let height = CGFloat(blocks) * Design.block
            path.addRoundedRect(
                in: CGRect(
                    x: Design.artOrigin.x + CGFloat(index) * (Design.block + Design.gap),
                    y: baseline - height,
                    width: Design.block,
                    height: height,
                ),
                cornerWidth: radius,
                cornerHeight: radius,
            )
        }
        return path
    }

    /// The record dot, level with the top of the tallest bar and with the left side of the first.
    static func dot() -> CGPath {
        CGPath(
            ellipseIn: CGRect(
                x: Design.artOrigin.x,
                y: Design.artOrigin.y,
                width: Design.dotDiameter,
                height: Design.dotDiameter,
            ),
            transform: nil,
        )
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

        context.addPath(Shapes.bars())
        context.setFillColor(Design.barColor.cgColor)
        context.fillPath()

        context.addPath(Shapes.dot())
        context.setFillColor(Design.dotColor.cgColor)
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
