#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: generate_tv_graphics.swift <banner_320x180.png> <icon_512x512.png>\n", stderr)
    exit(1)
}

let bannerURL = URL(fileURLWithPath: CommandLine.arguments[1])
let iconURL = URL(fileURLWithPath: CommandLine.arguments[2])

func makePNG(width: Int, height: Int, draw: (CGContext, CGFloat, CGFloat) -> Void) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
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
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: 1, y: -1)
    draw(ctx, CGFloat(width), CGFloat(height))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func drawSkyAndGround(ctx: CGContext, w: CGFloat, h: CGFloat, groundY: CGFloat) {
    let bands: [(CGFloat, CGFloat, CGFloat)] = [
        (0.01, 0.02, 0.08), (0.02, 0.04, 0.16), (0.03, 0.07, 0.25),
        (0.04, 0.11, 0.36), (0.05, 0.16, 0.48), (0.07, 0.22, 0.60),
        (0.09, 0.28, 0.72), (0.12, 0.36, 0.84), (0.16, 0.45, 0.92),
        (0.22, 0.56, 0.96), (0.29, 0.66, 0.98)
    ]
    let bh = groundY / CGFloat(bands.count)
    for (i, rgb) in bands.enumerated() {
        ctx.setFillColor(CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1))
        ctx.fill(CGRect(x: 0, y: CGFloat(i) * bh, width: w, height: bh + 2))
    }

    // Hills
    let hills = CGMutablePath()
    hills.move(to: CGPoint(x: 0, y: groundY))
    hills.addLine(to: CGPoint(x: w * 0.18, y: groundY - h * 0.10))
    hills.addLine(to: CGPoint(x: w * 0.36, y: groundY - h * 0.04))
    hills.addLine(to: CGPoint(x: w * 0.55, y: groundY - h * 0.12))
    hills.addLine(to: CGPoint(x: w * 0.76, y: groundY - h * 0.05))
    hills.addLine(to: CGPoint(x: w, y: groundY - h * 0.11))
    hills.addLine(to: CGPoint(x: w, y: groundY))
    hills.closeSubpath()
    ctx.setFillColor(CGColor(red: 0.12, green: 0.42, blue: 0.16, alpha: 1))
    ctx.addPath(hills); ctx.fillPath()

    // Runway
    ctx.setFillColor(CGColor(red: 0.46, green: 0.98, blue: 0.30, alpha: 1))
    ctx.fill(CGRect(x: 0, y: groundY, width: w, height: h - groundY))
    ctx.setFillColor(CGColor(red: 0.24, green: 0.78, blue: 0.14, alpha: 1))
    ctx.fill(CGRect(x: 0, y: groundY, width: w, height: max(2, h * 0.015)))
}

func drawBiplane(ctx: CGContext, cx: CGFloat, cy: CGFloat, scale: CGFloat, angleDeg: CGFloat, flipX: Bool, primary: (CGFloat, CGFloat, CGFloat), highlight: (CGFloat, CGFloat, CGFloat), shadow: (CGFloat, CGFloat, CGFloat)) {
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy)
    ctx.rotate(by: angleDeg * .pi / 180.0)
    ctx.scaleBy(x: flipX ? -scale : scale, y: scale)

    let outline = CGColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1)
    let p = CGColor(red: primary.0, green: primary.1, blue: primary.2, alpha: 1)
    let hi = CGColor(red: highlight.0, green: highlight.1, blue: highlight.2, alpha: 1)
    let sh = CGColor(red: shadow.0, green: shadow.1, blue: shadow.2, alpha: 1)

    ctx.setStrokeColor(outline); ctx.setLineWidth(2.4)
    ctx.move(to: CGPoint(x: 8, y: 4)); ctx.addLine(to: CGPoint(x: 7, y: 15)); ctx.strokePath()
    ctx.move(to: CGPoint(x: 0, y: 5)); ctx.addLine(to: CGPoint(x: 7, y: 15)); ctx.strokePath()
    ctx.setFillColor(outline); ctx.fillEllipse(in: CGRect(x: 2, y: 10, width: 10, height: 10))
    ctx.setFillColor(CGColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 1)); ctx.fillEllipse(in: CGRect(x: 5, y: 13, width: 4, height: 4))

    let rudder = CGMutablePath()
    rudder.move(to: CGPoint(x: -20, y: -1)); rudder.addLine(to: CGPoint(x: -26, y: -12))
    rudder.addLine(to: CGPoint(x: -31, y: -6)); rudder.addLine(to: CGPoint(x: -29, y: 2)); rudder.closeSubpath()
    ctx.setFillColor(p); ctx.addPath(rudder); ctx.fillPath()
    ctx.setStrokeColor(outline); ctx.setLineWidth(1.6); ctx.addPath(rudder); ctx.strokePath()

    let lw = CGPath(roundedRect: CGRect(x: -7, y: 4, width: 21, height: 4.5), cornerWidth: 2, cornerHeight: 2, transform: nil)
    ctx.setFillColor(sh); ctx.addPath(lw); ctx.fillPath()
    ctx.setStrokeColor(outline); ctx.setLineWidth(1.4); ctx.addPath(lw); ctx.strokePath()

    let body = CGMutablePath()
    body.move(to: CGPoint(x: 24, y: -5)); body.addLine(to: CGPoint(x: 5, y: -6))
    body.addLine(to: CGPoint(x: -27, y: -2)); body.addLine(to: CGPoint(x: -27, y: 3))
    body.addLine(to: CGPoint(x: 6, y: 6)); body.addLine(to: CGPoint(x: 23, y: 5)); body.closeSubpath()
    ctx.setFillColor(p); ctx.addPath(body); ctx.fillPath()
    ctx.setFillColor(CGColor(red: 0.78, green: 0.82, blue: 0.88, alpha: 1)); ctx.fill(CGRect(x: 16, y: -5, width: 8, height: 10))
    ctx.setStrokeColor(outline); ctx.setLineWidth(1.6); ctx.addPath(body); ctx.strokePath()

    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.92)); ctx.fill(CGRect(x: -17, y: -1, width: 13, height: 3))

    ctx.setStrokeColor(outline); ctx.setLineWidth(2.0)
    ctx.move(to: CGPoint(x: -2, y: -11)); ctx.addLine(to: CGPoint(x: -3, y: 4)); ctx.strokePath()
    ctx.move(to: CGPoint(x: 10, y: -11)); ctx.addLine(to: CGPoint(x: 9, y: 4)); ctx.strokePath()

    let uw = CGPath(roundedRect: CGRect(x: -5, y: -15, width: 23, height: 5), cornerWidth: 2, cornerHeight: 2, transform: nil)
    ctx.setFillColor(p); ctx.addPath(uw); ctx.fillPath()
    ctx.setFillColor(hi); ctx.fill(CGRect(x: -3, y: -14, width: 19, height: 1.8))
    ctx.setStrokeColor(outline); ctx.setLineWidth(1.4); ctx.addPath(uw); ctx.strokePath()

    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.75))
    ctx.fillEllipse(in: CGRect(x: 25, y: -12, width: 4, height: 24))
    ctx.restoreGState()
}

// 1. TV Banner (320 x 180)
let bannerData = makePNG(width: 320, height: 180) { ctx, w, h in
    drawSkyAndGround(ctx: ctx, w: w, h: h, groundY: 152)

    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
    let bannerStars: [(CGFloat, CGFloat, CGFloat)] = [(32, 24, 1.5), (86, 18, 1.2), (168, 20, 1.6), (242, 16, 1.3), (288, 30, 1.5), (60, 42, 1.1)]
    for (sx, sy, r) in bannerStars {
        ctx.fillEllipse(in: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2))
    }

    ctx.setStrokeColor(CGColor(red: 1, green: 0.90, blue: 0.35, alpha: 0.95))
    ctx.setLineWidth(3)
    ctx.move(to: CGPoint(x: 112, y: 112)); ctx.addLine(to: CGPoint(x: 196, y: 66)); ctx.strokePath()

    drawBiplane(ctx: ctx, cx: 74, cy: 118, scale: 1.15, angleDeg: -22, flipX: false, primary: (0.16, 0.50, 0.99), highlight: (0.52, 0.78, 1.00), shadow: (0.08, 0.24, 0.62))
    drawBiplane(ctx: ctx, cx: 248, cy: 58, scale: 0.98, angleDeg: 18, flipX: true, primary: (1.00, 0.56, 0.08), highlight: (1.00, 0.80, 0.36), shadow: (0.68, 0.28, 0.04))

    // Draw bold crisp title centered
    ctx.saveGState()
    ctx.translateBy(x: 0, y: h)
    ctx.scaleBy(x: 1, y: -1)
    let title = "DOGFIGHT ARENA" as NSString
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 28, weight: .black),
        .foregroundColor: NSColor(red: 0.46, green: 1.0, blue: 0.30, alpha: 1),
        .strokeColor: NSColor.black,
        .strokeWidth: -3.5
    ]
    let size = title.size(withAttributes: attrs)
    title.draw(at: CGPoint(x: (w - size.width) * 0.5, y: 64), withAttributes: attrs)

    let sub = "4-PLAYER BIPLANE COMBAT" as NSString
    let subAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .bold),
        .foregroundColor: NSColor(red: 1.0, green: 0.92, blue: 0.28, alpha: 1)
    ]
    let subSize = sub.size(withAttributes: subAttrs)
    sub.draw(at: CGPoint(x: (w - subSize.width) * 0.5, y: 48), withAttributes: subAttrs)
    ctx.restoreGState()
}
try FileManager.default.createDirectory(at: bannerURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try bannerData.write(to: bannerURL)

// 2. App Icon (512 x 512)
let iconData = makePNG(width: 512, height: 512) { ctx, w, h in
    let rect = CGRect(x: 16, y: 16, width: w - 32, height: h - 32)
    let clip = CGPath(roundedRect: rect, cornerWidth: 96, cornerHeight: 96, transform: nil)
    ctx.saveGState(); ctx.addPath(clip); ctx.clip()
    drawSkyAndGround(ctx: ctx, w: w, h: h, groundY: 422)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
    let iconStars: [(CGFloat, CGFloat, CGFloat)] = [(105, 92, 3.5), (170, 72, 2.8), (255, 96, 3.8), (340, 78, 2.8), (410, 108, 3.5)]
    for (sx, sy, r) in iconStars {
        ctx.fillEllipse(in: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2))
    }
    ctx.setStrokeColor(CGColor(red: 1, green: 0.90, blue: 0.35, alpha: 0.95))
    ctx.setLineWidth(7); ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: 235, y: 270)); ctx.addLine(to: CGPoint(x: 300, y: 228)); ctx.strokePath()
    drawBiplane(ctx: ctx, cx: 178, cy: 298, scale: 3.1, angleDeg: -26, flipX: false, primary: (0.16, 0.50, 0.99), highlight: (0.52, 0.78, 1.00), shadow: (0.08, 0.24, 0.62))
    drawBiplane(ctx: ctx, cx: 342, cy: 184, scale: 2.55, angleDeg: 18, flipX: true, primary: (1.00, 0.56, 0.08), highlight: (1.00, 0.80, 0.36), shadow: (0.68, 0.28, 0.04))
    ctx.restoreGState()
    ctx.setStrokeColor(CGColor(red: 0.12, green: 0.18, blue: 0.32, alpha: 0.75))
    ctx.setLineWidth(8); ctx.addPath(clip); ctx.strokePath()
}
try FileManager.default.createDirectory(at: iconURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try iconData.write(to: iconURL)
