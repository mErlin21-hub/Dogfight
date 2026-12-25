#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_app_icon.swift <output.icns>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let tempDir = FileManager.default.temporaryDirectory
    .appendingPathComponent("dogfight-icon-\(UUID().uuidString)")
let iconsetURL = tempDir.appendingPathComponent("AppIcon.iconset")

try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempDir) }

func drawIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext

    // Flip to top-left origin for straightforward illustration coordinates (0..1024).
    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: s / 1024.0, y: -s / 1024.0)

    let outerInset: CGFloat = 68
    let iconRect = CGRect(x: outerInset, y: outerInset, width: 1024 - outerInset * 2, height: 1024 - outerInset * 2)
    let cornerRadius: CGFloat = 196
    let squircle = CGPath(roundedRect: iconRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Amiga-inspired cobalt banded sky
    let bandColors: [(CGFloat, CGFloat, CGFloat)] = [
        (0.01, 0.02, 0.08), (0.02, 0.04, 0.16), (0.03, 0.07, 0.25),
        (0.04, 0.11, 0.36), (0.05, 0.16, 0.48), (0.07, 0.22, 0.60),
        (0.09, 0.28, 0.72), (0.12, 0.36, 0.84), (0.16, 0.45, 0.92),
        (0.22, 0.56, 0.96), (0.29, 0.66, 0.98)
    ]
    let groundY: CGFloat = 826
    let bandH = (groundY - iconRect.minY) / CGFloat(bandColors.count)
    for (i, rgb) in bandColors.enumerated() {
        ctx.setFillColor(CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1))
        ctx.fill(CGRect(x: iconRect.minX, y: iconRect.minY + CGFloat(i) * bandH, width: iconRect.width, height: bandH + 2))
    }

    // Crisp upper-sky stars
    let stars: [(CGFloat, CGFloat, CGFloat)] = [
        (210, 185, 6), (340, 145, 5), (510, 190, 7), (680, 155, 5),
        (820, 210, 6), (270, 275, 4), (620, 260, 4.5), (760, 315, 4)
    ]
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
    for (sx, sy, r) in stars {
        ctx.fillEllipse(in: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2))
    }

    // Distant hill silhouette
    let hills = CGMutablePath()
    hills.move(to: CGPoint(x: iconRect.minX, y: groundY))
    hills.addLine(to: CGPoint(x: 200, y: 740))
    hills.addLine(to: CGPoint(x: 380, y: 780))
    hills.addLine(to: CGPoint(x: 560, y: 720))
    hills.addLine(to: CGPoint(x: 750, y: 768))
    hills.addLine(to: CGPoint(x: iconRect.maxX, y: 735))
    hills.addLine(to: CGPoint(x: iconRect.maxX, y: groundY))
    hills.closeSubpath()
    ctx.setFillColor(CGColor(red: 0.12, green: 0.42, blue: 0.16, alpha: 1))
    ctx.addPath(hills)
    ctx.fillPath()

    // Classic bright green runway strip
    ctx.setFillColor(CGColor(red: 0.46, green: 0.98, blue: 0.30, alpha: 1))
    ctx.fill(CGRect(x: iconRect.minX, y: groundY, width: iconRect.width, height: iconRect.maxY - groundY))
    ctx.setFillColor(CGColor(red: 0.24, green: 0.78, blue: 0.14, alpha: 1))
    ctx.fill(CGRect(x: iconRect.minX, y: groundY, width: iconRect.width, height: 12))

    // Helper to draw a bold crisp vector biplane silhouette (centered at 0,0, facing +X).
    func drawBiplane(
        cx: CGFloat,
        cy: CGFloat,
        scale: CGFloat,
        angleDeg: CGFloat,
        flipX: Bool,
        primary: (CGFloat, CGFloat, CGFloat),
        highlight: (CGFloat, CGFloat, CGFloat),
        shadow: (CGFloat, CGFloat, CGFloat)
    ) {
        ctx.saveGState()
        ctx.translateBy(x: cx, y: cy)
        ctx.rotate(by: angleDeg * .pi / 180.0)
        ctx.scaleBy(x: flipX ? -scale : scale, y: scale)

        let outline = CGColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1)
        let primColor = CGColor(red: primary.0, green: primary.1, blue: primary.2, alpha: 1)
        let hiColor = CGColor(red: highlight.0, green: highlight.1, blue: highlight.2, alpha: 1)
        let shColor = CGColor(red: shadow.0, green: shadow.1, blue: shadow.2, alpha: 1)

        // Wheel & struts
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(7)
        ctx.move(to: CGPoint(x: 16, y: 8)); ctx.addLine(to: CGPoint(x: 14, y: 34)); ctx.strokePath()
        ctx.move(to: CGPoint(x: -2, y: 10)); ctx.addLine(to: CGPoint(x: 14, y: 34)); ctx.strokePath()
        ctx.setFillColor(outline)
        ctx.fillEllipse(in: CGRect(x: 2, y: 22, width: 24, height: 24))
        ctx.setFillColor(CGColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: 9, y: 29, width: 10, height: 10))

        // Rudder
        let rudder = CGMutablePath()
        rudder.move(to: CGPoint(x: -44, y: -2))
        rudder.addLine(to: CGPoint(x: -58, y: -28))
        rudder.addQuadCurve(to: CGPoint(x: -72, y: -14), control: CGPoint(x: -70, y: -30))
        rudder.addLine(to: CGPoint(x: -66, y: 4))
        rudder.closeSubpath()
        ctx.setFillColor(primColor); ctx.addPath(rudder); ctx.fillPath()
        ctx.setStrokeColor(outline); ctx.setLineWidth(4); ctx.addPath(rudder); ctx.strokePath()

        // Lower wing
        let lowerWing = CGPath(roundedRect: CGRect(x: -18, y: 9, width: 48, height: 11), cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(shColor); ctx.addPath(lowerWing); ctx.fillPath()
        ctx.setStrokeColor(outline); ctx.setLineWidth(3.5); ctx.addPath(lowerWing); ctx.strokePath()

        // Fuselage
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 54, y: -11))
        body.addLine(to: CGPoint(x: 12, y: -14))
        body.addLine(to: CGPoint(x: -62, y: -4))
        body.addLine(to: CGPoint(x: -62, y: 7))
        body.addLine(to: CGPoint(x: 16, y: 15))
        body.addLine(to: CGPoint(x: 52, y: 12))
        body.addQuadCurve(to: CGPoint(x: 54, y: -11), control: CGPoint(x: 62, y: 0))
        body.closeSubpath()
        ctx.setFillColor(primColor); ctx.addPath(body); ctx.fillPath()

        // Nose cowl
        let cowl = CGRect(x: 36, y: -12, width: 20, height: 24)
        ctx.setFillColor(CGColor(red: 0.78, green: 0.82, blue: 0.88, alpha: 1))
        ctx.fill(cowl)
        ctx.setStrokeColor(outline); ctx.setLineWidth(4); ctx.addPath(body); ctx.strokePath()

        // Racing stripe
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.92))
        ctx.fill(CGRect(x: -40, y: -3, width: 32, height: 7))

        // Struts
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(5)
        ctx.move(to: CGPoint(x: -6, y: -24)); ctx.addLine(to: CGPoint(x: -8, y: 10)); ctx.strokePath()
        ctx.move(to: CGPoint(x: 22, y: -24)); ctx.addLine(to: CGPoint(x: 20, y: 10)); ctx.strokePath()

        // Upper wing
        let upperWing = CGPath(roundedRect: CGRect(x: -14, y: -34, width: 52, height: 12), cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(primColor); ctx.addPath(upperWing); ctx.fillPath()
        ctx.setFillColor(hiColor)
        ctx.fill(CGRect(x: -10, y: -32, width: 44, height: 4))
        ctx.setStrokeColor(outline); ctx.setLineWidth(3.5); ctx.addPath(upperWing); ctx.strokePath()

        // Spinner & prop blur
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.78))
        ctx.fillEllipse(in: CGRect(x: 56, y: -28, width: 10, height: 56))
        let spinner = CGMutablePath()
        spinner.move(to: CGPoint(x: 54, y: -8))
        spinner.addLine(to: CGPoint(x: 68, y: 0))
        spinner.addLine(to: CGPoint(x: 54, y: 8))
        spinner.closeSubpath()
        ctx.setFillColor(hiColor); ctx.addPath(spinner); ctx.fillPath()
        ctx.setStrokeColor(outline); ctx.setLineWidth(3); ctx.addPath(spinner); ctx.strokePath()

        ctx.restoreGState()
    }

    // Gold tracer streak crossing diagonally between the two planes
    ctx.setStrokeColor(CGColor(red: 1.0, green: 0.90, blue: 0.35, alpha: 0.95))
    ctx.setLineWidth(11)
    ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: 470, y: 540))
    ctx.addLine(to: CGPoint(x: 600, y: 455))
    ctx.strokePath()
    ctx.setFillColor(CGColor(red: 1, green: 0.98, blue: 0.72, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: 612, y: 432, width: 22, height: 22))

    // Blue ace climbing left-to-right
    drawBiplane(
        cx: 355, cy: 590, scale: 3.1, angleDeg: -26, flipX: false,
        primary: (0.16, 0.50, 0.99), highlight: (0.52, 0.78, 1.00), shadow: (0.08, 0.24, 0.62)
    )

    // Orange rival banking overhead right-to-left
    drawBiplane(
        cx: 680, cy: 365, scale: 2.55, angleDeg: 18, flipX: true,
        primary: (1.00, 0.56, 0.08), highlight: (1.00, 0.80, 0.36), shadow: (0.68, 0.28, 0.04)
    )

    ctx.restoreGState()

    // Subtle crisp border stroke around squircle
    ctx.setStrokeColor(CGColor(red: 0.12, green: 0.18, blue: 0.32, alpha: 0.75))
    ctx.setLineWidth(14)
    ctx.addPath(squircle)
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in specs {
    let data = drawIcon(size: px)
    try data.write(to: iconsetURL.appendingPathComponent(name))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    fputs("iconutil failed with exit code \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}
