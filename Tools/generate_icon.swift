#!/usr/bin/env swift
// Generates Pong Pop's app icon PNGs and asset catalog metadata.
// Usage: xcrun swift Tools/generate_icon.swift [AppIcon.appiconset path]
// Draws a rounded ink tile, neon cyan paddle, magenta ball, pop rings and
// glow, then exports every macOS icon size plus AccentColor / catalog JSON.

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let defaultOut = "PongPop/Resources/Assets.xcassets/AppIcon.appiconset"
let outputDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : defaultOut
let assetsDir = (outputDir as NSString).deletingLastPathComponent
let fm = FileManager.default
try? fm.createDirectory(atPath: outputDir, withIntermediateDirectories: true)
try? fm.createDirectory(atPath: assetsDir, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(red: r, green: g, blue: b, alpha: alpha)
}

func gradient(_ colors: [CGColor], _ locations: [CGFloat]? = nil) -> CGGradient? {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    if let locations = locations {
        return CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)
    }
    return CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)
}

func roundedPath(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func fillRounded(_ ctx: CGContext, _ rect: CGRect, _ radius: CGFloat, _ fill: CGColor) {
    ctx.addPath(roundedPath(rect, radius))
    ctx.setFillColor(fill)
    ctx.fillPath()
}

func strokeRounded(_ ctx: CGContext, _ rect: CGRect, _ radius: CGFloat, _ stroke: CGColor, _ width: CGFloat) {
    ctx.addPath(roundedPath(rect, radius))
    ctx.setStrokeColor(stroke)
    ctx.setLineWidth(width)
    ctx.strokePath()
}

func drawIcon(_ ctx: CGContext, pixelSize: Int) {
    let size = CGFloat(pixelSize)
    let scale = size / 1024.0
    ctx.saveGState()
    ctx.scaleBy(x: scale, y: scale)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let tile = CGRect(x: 92, y: 92, width: 840, height: 840)
    let tilePath = roundedPath(tile, 190)

    // Base tile.
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    if let base = gradient([color(0x20336F), color(0x101A44), color(0x070B1F)], [0.0, 0.48, 1.0]) {
        ctx.drawLinearGradient(base,
                               start: CGPoint(x: 512, y: 932),
                               end: CGPoint(x: 512, y: 92),
                               options: [])
    }

    // Neon atmosphere.
    if let cyanGlow = gradient([color(0x35F2FF, 0.30), color(0x35F2FF, 0.0)]) {
        ctx.drawRadialGradient(cyanGlow,
                               startCenter: CGPoint(x: 760, y: 710), startRadius: 0,
                               endCenter: CGPoint(x: 760, y: 710), endRadius: 430,
                               options: [])
    }
    if let magGlow = gradient([color(0xFF3D9A, 0.26), color(0xFF3D9A, 0.0)]) {
        ctx.drawRadialGradient(magGlow,
                               startCenter: CGPoint(x: 330, y: 300), startRadius: 0,
                               endCenter: CGPoint(x: 330, y: 300), endRadius: 400,
                               options: [])
    }

    // Dot grid.
    ctx.setFillColor(color(0xA9C4FF, 0.10))
    var gy: CGFloat = 150
    while gy < 890 {
        var gx: CGFloat = 150
        while gx < 890 {
            ctx.fillEllipse(in: CGRect(x: gx - 2.2, y: gy - 2.2, width: 4.4, height: 4.4))
            gx += 52
        }
        gy += 52
    }

    // Centre dashed line.
    ctx.saveGState()
    ctx.setStrokeColor(color(0xFFFFFF, 0.10))
    ctx.setLineWidth(6)
    ctx.setLineDash(phase: 0, lengths: [16, 22])
    ctx.move(to: CGPoint(x: 512, y: 160))
    ctx.addLine(to: CGPoint(x: 512, y: 864))
    ctx.strokePath()
    ctx.restoreGState()

    // Ball trail.
    fillRounded(ctx, CGRect(x: 344, y: 500, width: 150, height: 24), 12, color(0x35F2FF, 0.12))
    fillRounded(ctx, CGRect(x: 390, y: 494, width: 136, height: 36), 18, color(0x9BF7FF, 0.24))
    fillRounded(ctx, CGRect(x: 444, y: 486, width: 112, height: 52), 26, color(0xE8FDFF, 0.38))

    // Paddle.
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 44, color: color(0x35F2FF, 0.85))
    fillRounded(ctx, CGRect(x: 246, y: 330, width: 94, height: 364), 47, color(0x35F2FF, 1.0))
    ctx.restoreGState()
    if let paddleGrad = gradient([color(0xC8FDFF), color(0x35F2FF), color(0x0FB6CC)], [0.0, 0.55, 1.0]) {
        ctx.saveGState()
        ctx.addPath(roundedPath(CGRect(x: 250, y: 334, width: 86, height: 356), 43))
        ctx.clip()
        ctx.drawLinearGradient(paddleGrad,
                               start: CGPoint(x: 293, y: 690),
                               end: CGPoint(x: 293, y: 334),
                               options: [])
        ctx.restoreGState()
    }
    fillRounded(ctx, CGRect(x: 268, y: 366, width: 16, height: 280), 8, color(0xFFFFFF, 0.55))

    // Pop rings behind the ball.
    ctx.saveGState()
    ctx.setStrokeColor(color(0xFF3D9A, 0.38))
    ctx.setLineWidth(10)
    ctx.addArc(center: CGPoint(x: 648, y: 512), radius: 166,
               startAngle: CGFloat(0.35 * Double.pi), endAngle: CGFloat(1.35 * Double.pi), clockwise: false)
    ctx.strokePath()
    ctx.setStrokeColor(color(0x35F2FF, 0.30))
    ctx.setLineWidth(7)
    ctx.addArc(center: CGPoint(x: 648, y: 512), radius: 232,
               startAngle: CGFloat(-0.30 * Double.pi), endAngle: CGFloat(0.55 * Double.pi), clockwise: false)
    ctx.strokePath()
    ctx.restoreGState()

    // Ball.
    let ballCenter = CGPoint(x: 648, y: 512)
    let ballRect = CGRect(x: ballCenter.x - 88, y: ballCenter.y - 88, width: 176, height: 176)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 52, color: color(0xFF3D9A, 0.9))
    ctx.setFillColor(color(0xFF3D9A))
    ctx.fillEllipse(in: ballRect)
    ctx.restoreGState()
    if let ballGrad = gradient([color(0xFFE3F2), color(0xFF7FBC), color(0xE21B78)], [0.0, 0.45, 1.0]) {
        ctx.saveGState()
        ctx.addEllipse(in: ballRect)
        ctx.clip()
        ctx.drawRadialGradient(ballGrad,
                               startCenter: CGPoint(x: 612, y: 552), startRadius: 6,
                               endCenter: CGPoint(x: 648, y: 512), endRadius: 130,
                               options: [])
        ctx.restoreGState()
    }
    ctx.setFillColor(color(0xFFFFFF, 0.92))
    ctx.fillEllipse(in: CGRect(x: 598, y: 548, width: 38, height: 38))

    // Spark.
    ctx.saveGState()
    ctx.setStrokeColor(color(0xFFFFFF, 0.9))
    ctx.setLineWidth(12)
    ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: 806, y: 674))
    ctx.addLine(to: CGPoint(x: 806, y: 746))
    ctx.move(to: CGPoint(x: 770, y: 710))
    ctx.addLine(to: CGPoint(x: 842, y: 710))
    ctx.strokePath()
    ctx.restoreGState()

    ctx.restoreGState() // end tile clip

    // Border + inner highlight.
    strokeRounded(ctx, tile, 190, color(0x35F2FF, 0.55), 10)
    strokeRounded(ctx, tile.insetBy(dx: 12, dy: 12), 178, color(0xFFFFFF, 0.10), 3)

    ctx.restoreGState()
}

func renderPNG(pixelSize: Int, path: String) -> Bool {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(data: nil,
                              width: pixelSize,
                              height: pixelSize,
                              bitsPerComponent: 8,
                              bytesPerRow: 0,
                              space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        return false
    }
    ctx.clear(CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    drawIcon(ctx, pixelSize: pixelSize)
    guard let image = ctx.makeImage() else { return false }
    let url = URL(fileURLWithPath: path)
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL,
                                                            UTType.png.identifier as CFString,
                                                            1, nil) else {
        return false
    }
    CGImageDestinationAddImage(destination, image, nil)
    return CGImageDestinationFinalize(destination)
}

struct IconEntry: Codable {
    let filename: String
    let idiom: String
    let scale: String
    let size: String
}

struct IconSet: Codable {
    let images: [IconEntry]
    let info: [String: String]
}

let entries: [(points: Int, scale: Int)] = [
    (16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2),
    (256, 1), (256, 2), (512, 1), (512, 2),
]

var iconEntries: [IconEntry] = []
for (points, scale) in entries {
    let pixels = points * scale
    let scaleText = scale == 1 ? "1x" : "2x"
    let filename = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    let path = (outputDir as NSString).appendingPathComponent(filename)
    if renderPNG(pixelSize: pixels, path: path) {
        iconEntries.append(IconEntry(filename: filename, idiom: "mac", scale: scaleText, size: "\(points)x\(points)"))
        print("icon \(points)x\(points)@\(scaleText) -> \(filename)")
    } else {
        fputs("failed to render \(filename)\n", stderr)
        exit(1)
    }
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
let iconSet = IconSet(images: iconEntries, info: ["author": "xcode", "version": "1"])
try encoder.encode(iconSet).write(to: URL(fileURLWithPath: (outputDir as NSString).appendingPathComponent("Contents.json")))

let catalog: [String: Any] = ["info": ["author": "xcode", "version": 1]]
let catalogData = try JSONSerialization.data(withJSONObject: catalog, options: [.prettyPrinted, .sortedKeys])
try catalogData.write(to: URL(fileURLWithPath: (assetsDir as NSString).appendingPathComponent("Contents.json")))

let accentDir = (assetsDir as NSString).appendingPathComponent("AccentColor.colorset")
try? fm.createDirectory(atPath: accentDir, withIntermediateDirectories: true)
let accent: [String: Any] = [
    "colors": [[
        "idiom": "universal",
        "color": [
            "color-space": "srgb",
            "components": ["red": "0x35", "green": "0xF2", "blue": "0xFF", "alpha": "1.000"],
        ],
    ]],
    "info": ["author": "xcode", "version": 1],
]
let accentData = try JSONSerialization.data(withJSONObject: accent, options: [.prettyPrinted, .sortedKeys])
try accentData.write(to: URL(fileURLWithPath: (accentDir as NSString).appendingPathComponent("Contents.json")))

print("Wrote app icon + AccentColor to \(assetsDir)")
