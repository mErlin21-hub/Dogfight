#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Clean-room itch.io cover (630x500 PNG) + widescreen banner (960x240 PNG) generator
// matching Dogfight Arena's visual style.

let coverOutPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "dist/itch-cover-630x500.png"
let bannerOutPath = CommandLine.arguments.count > 2
    ? CommandLine.arguments[2]
    : "dist/itch-banner-960x240.png"

let skyBands: [(CGFloat, CGFloat, CGFloat)] = [
    (0.00, 0.00, 0.08), (0.00, 0.00, 0.16), (0.00, 0.00, 0.25), (0.00, 0.00, 0.34),
    (0.00, 0.00, 0.44), (0.00, 0.00, 0.54), (0.00, 0.00, 0.64), (0.00, 0.00, 0.74),
    (0.00, 0.00, 0.84), (0.00, 0.00, 0.94), (0.02, 0.10, 0.96), (0.06, 0.20, 0.96),
    (0.11, 0.30, 0.96), (0.16, 0.40, 0.97), (0.22, 0.50, 0.97), (0.29, 0.62, 0.97),
]

func makeCtx(_ W: Int, _ H: Int) -> CGContext {
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: W,
        height: H,
        bitsPerComponent: 8,
        bytesPerRow: W * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fputs("Failed to create CGContext\n", stderr)
        exit(1)
    }
    return ctx
}

func saveCtx(_ ctx: CGContext, _ outPath: String, _ label: String) throws {
    guard let image = ctx.makeImage() else {
        fputs("Failed to finalize image\n", stderr)
        exit(1)
    }
    let rep = NSBitmapImageRep(cgImage: image)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to encode PNG\n", stderr)
        exit(1)
    }
    let outURL = URL(fileURLWithPath: outPath)
    try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try png.write(to: outURL)
    print("Wrote \(label): \(outPath) (\(png.count) bytes)")
}

func drawSkyAndGround(_ ctx: CGContext, _ W: Int, _ H: Int, _ groundY: CGFloat, _ hillAmp: CGFloat, _ starCount: Int) {
    let skyH = CGFloat(H) - groundY
    let bh = skyH / CGFloat(skyBands.count)
    for (i, c) in skyBands.enumerated() {
        ctx.setFillColor(red: c.0, green: c.1, blue: c.2, alpha: 1.0)
        let y = CGFloat(H) - CGFloat(i + 1) * bh
        ctx.fill(CGRect(x: 0, y: y - 1, width: CGFloat(W), height: bh + 2))
    }

    ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.85)
    var rng: UInt64 = 0x7A6E3B91
    for _ in 0..<starCount {
        rng = rng &* 6364136223846793005 &+ 1
        let sx = CGFloat((rng >> 12) % UInt64(W))
        rng = rng &* 6364136223846793005 &+ 1
        let sy = CGFloat(H) - CGFloat((rng >> 16) % UInt64(max(40, Int(skyH * 0.42)))) - 8
        ctx.fill(CGRect(x: sx, y: sy, width: 2.5, height: 2.5))
    }

    ctx.beginPath()
    ctx.move(to: CGPoint(x: 0, y: groundY))
    for x in stride(from: 0, through: W + 20, by: 20) {
        let n = Double(x) / Double(W)
        let ry = Double(hillAmp) * (0.55 + sin(n * .pi * 4.5) * 0.25 + sin(n * .pi * 9.0) * 0.12)
        ctx.addLine(to: CGPoint(x: CGFloat(x), y: groundY + CGFloat(ry)))
    }
    ctx.addLine(to: CGPoint(x: CGFloat(W), y: groundY))
    ctx.closePath()
    ctx.setFillColor(red: 0.14, green: 0.44, blue: 0.16, alpha: 1.0)
    ctx.fillPath()

    ctx.setFillColor(red: 0.46, green: 0.98, blue: 0.30, alpha: 1.0)
    ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(W), height: groundY))
    ctx.setFillColor(red: 0.28, green: 0.82, blue: 0.16, alpha: 1.0)
    ctx.fill(CGRect(x: 0, y: groundY - 4, width: CGFloat(W), height: 4))
}

func drawHangar(_ ctx: CGContext, _ cx: CGFloat, _ groundY: CGFloat, _ hw: CGFloat, _ hh: CGFloat) {
    let hx = cx - hw * 0.5
    ctx.setFillColor(red: 0.90, green: 0.89, blue: 0.81, alpha: 1.0)
    ctx.fill(CGRect(x: hx, y: groundY, width: hw, height: hh))
    ctx.beginPath()
    ctx.move(to: CGPoint(x: hx - 8, y: groundY + hh - 2))
    ctx.addLine(to: CGPoint(x: cx, y: groundY + hh + hh * 0.42))
    ctx.addLine(to: CGPoint(x: hx + hw + 8, y: groundY + hh - 2))
    ctx.closePath()
    ctx.setFillColor(red: 0.54, green: 0.20, blue: 0.09, alpha: 1.0)
    ctx.fillPath()
    let dw = hw * 0.42
    ctx.setFillColor(red: 0.28, green: 0.12, blue: 0.05, alpha: 1.0)
    ctx.fill(CGRect(x: cx - dw * 0.5, y: groundY, width: dw, height: hh * 0.62))
}

func drawCloud(_ ctx: CGContext, _ cx: CGFloat, _ cy: CGFloat, _ cw: CGFloat, _ ch: CGFloat) {
    ctx.setFillColor(red: 0.93, green: 0.95, blue: 0.98, alpha: 0.92)
    ctx.fillEllipse(in: CGRect(x: cx - cw * 0.52, y: cy - ch * 0.45, width: cw * 1.04, height: ch))
    ctx.fillEllipse(in: CGRect(x: cx - cw * 0.72, y: cy - ch * 0.52, width: cw * 0.88, height: ch * 0.78))
    ctx.fillEllipse(in: CGRect(x: cx - cw * 0.16, y: cy - ch * 0.50, width: cw * 0.92, height: ch * 0.82))
}

func drawPlane(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ angleDeg: CGFloat, _ flip: Bool,
               _ prim: (CGFloat, CGFloat, CGFloat), _ hi: (CGFloat, CGFloat, CGFloat),
               _ sh: (CGFloat, CGFloat, CGFloat), _ scale: CGFloat) {
    ctx.saveGState()
    ctx.translateBy(x: x, y: y)
    ctx.rotate(by: angleDeg * .pi / 180.0)
    ctx.scaleBy(x: flip ? -scale : scale, y: scale)

    ctx.setStrokeColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 1.0)
    ctx.setLineWidth(2.2)
    ctx.move(to: CGPoint(x: 11, y: -5)); ctx.addLine(to: CGPoint(x: 9, y: -15)); ctx.strokePath()
    ctx.move(to: CGPoint(x: 3, y: -5.5)); ctx.addLine(to: CGPoint(x: 9, y: -15)); ctx.strokePath()
    ctx.setFillColor(red: 0.12, green: 0.13, blue: 0.15, alpha: 1.0)
    ctx.fillEllipse(in: CGRect(x: 4.5, y: -19.5, width: 9, height: 9))

    ctx.beginPath()
    ctx.move(to: CGPoint(x: -20, y: 1)); ctx.addLine(to: CGPoint(x: -26, y: 12))
    ctx.addLine(to: CGPoint(x: -31, y: 6)); ctx.addLine(to: CGPoint(x: -28, y: -1.5))
    ctx.closePath()
    ctx.setFillColor(red: prim.0, green: prim.1, blue: prim.2, alpha: 1.0)
    ctx.fillPath()

    ctx.beginPath()
    ctx.move(to: CGPoint(x: 24, y: 4.8)); ctx.addLine(to: CGPoint(x: 15, y: 6.4))
    ctx.addLine(to: CGPoint(x: -26, y: 1.8)); ctx.addLine(to: CGPoint(x: -26, y: -2.8))
    ctx.addLine(to: CGPoint(x: 22.5, y: -5.2)); ctx.addLine(to: CGPoint(x: 25, y: 0))
    ctx.closePath()
    ctx.setFillColor(red: prim.0, green: prim.1, blue: prim.2, alpha: 1.0)
    ctx.fillPath()
    ctx.setStrokeColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 1.0)
    ctx.setLineWidth(1.5)
    ctx.beginPath()
    ctx.move(to: CGPoint(x: 24, y: 4.8)); ctx.addLine(to: CGPoint(x: 15, y: 6.4))
    ctx.addLine(to: CGPoint(x: -26, y: 1.8)); ctx.addLine(to: CGPoint(x: -26, y: -2.8))
    ctx.addLine(to: CGPoint(x: 22.5, y: -5.2)); ctx.addLine(to: CGPoint(x: 25, y: 0))
    ctx.closePath()
    ctx.strokePath()

    ctx.setFillColor(red: sh.0, green: sh.1, blue: sh.2, alpha: 1.0)
    ctx.fill(CGRect(x: -6.5, y: -8.2, width: 20.5, height: 4.2))
    ctx.setFillColor(red: prim.0, green: prim.1, blue: prim.2, alpha: 1.0)
    ctx.fill(CGRect(x: -4.5, y: 10.2, width: 22.5, height: 4.6))
    ctx.setFillColor(red: hi.0, green: hi.1, blue: hi.2, alpha: 1.0)
    ctx.fill(CGRect(x: -3.2, y: 12.6, width: 19.5, height: 1.8))

    ctx.setStrokeColor(red: 0.46, green: 0.30, blue: 0.16, alpha: 1.0)
    ctx.setLineWidth(1.6)
    ctx.move(to: CGPoint(x: -1.5, y: 10.5)); ctx.addLine(to: CGPoint(x: -2.7, y: -4.5)); ctx.strokePath()
    ctx.move(to: CGPoint(x: 10.5, y: 10.5)); ctx.addLine(to: CGPoint(x: 9.3, y: -4.5)); ctx.strokePath()
    ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.65)
    ctx.fillEllipse(in: CGRect(x: 25.5, y: -11, width: 3.5, height: 22))
    ctx.restoreGState()
}

func drawTitleBlock(_ ctx: CGContext, _ W: Int, _ titleY: CGFloat, _ titleSize: CGFloat, _ subY: CGFloat, _ subSize: CGFloat) {
    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx

    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.78)
    shadow.shadowBlurRadius = 6
    shadow.shadowOffset = NSSize(width: 0, height: -4)

    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: titleSize, weight: .black),
        .foregroundColor: NSColor(red: 0.24, green: 1.0, blue: 0.05, alpha: 1.0),
        .shadow: shadow,
    ]
    let title = "DOGFIGHT ARENA" as NSString
    let ts = title.size(withAttributes: titleAttrs)
    title.draw(at: NSPoint(x: (CGFloat(W) - ts.width) * 0.5, y: titleY), withAttributes: titleAttrs)

    let subAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: subSize, weight: .bold),
        .foregroundColor: NSColor(red: 1.0, green: 0.94, blue: 0.25, alpha: 1.0),
        .shadow: shadow,
    ]
    let sub = "1–4 PLAYER BIPLANE COMBAT" as NSString
    let ss = sub.size(withAttributes: subAttrs)
    sub.draw(at: NSPoint(x: (CGFloat(W) - ss.width) * 0.5, y: subY), withAttributes: subAttrs)

    NSGraphicsContext.restoreGraphicsState()
}

// 1. Cover Image (630x500)
do {
    let W = 630
    let H = 500
    let ctx = makeCtx(W, H)
    drawSkyAndGround(ctx, W, H, 78, 82, 48)
    drawHangar(ctx, 315, 78, 90, 42)
    drawCloud(ctx, 130, 340, 110, 44)
    drawCloud(ctx, 515, 290, 120, 48)

    ctx.setStrokeColor(red: 1.0, green: 0.94, blue: 0.55, alpha: 0.9)
    ctx.setLineWidth(3.0)
    ctx.move(to: CGPoint(x: 245, y: 215)); ctx.addLine(to: CGPoint(x: 295, y: 228)); ctx.strokePath()
    ctx.move(to: CGPoint(x: 335, y: 238)); ctx.addLine(to: CGPoint(x: 380, y: 250)); ctx.strokePath()

    drawPlane(ctx, 180, 196, 15, false, (0.16, 0.48, 0.98), (0.48, 0.74, 1.0), (0.08, 0.24, 0.62), 2.15)
    drawPlane(ctx, 465, 250, -14, true, (1.0, 0.56, 0.08), (1.0, 0.80, 0.36), (0.66, 0.28, 0.04), 2.05)
    drawTitleBlock(ctx, W, 405, 54, 372, 20)
    try saveCtx(ctx, coverOutPath, "itch.io cover")
}

// 2. Widescreen Header Banner (960x240)
do {
    let W = 960
    let H = 240
    let ctx = makeCtx(W, H)
    drawSkyAndGround(ctx, W, H, 28, 46, 56)
    drawHangar(ctx, 480, 28, 66, 30)
    drawCloud(ctx, 250, 182, 92, 30)
    drawCloud(ctx, 735, 190, 96, 30)

    ctx.setStrokeColor(red: 1.0, green: 0.94, blue: 0.55, alpha: 0.92)
    ctx.setLineWidth(2.6)
    ctx.move(to: CGPoint(x: 185, y: 126)); ctx.addLine(to: CGPoint(x: 230, y: 136)); ctx.strokePath()
    ctx.move(to: CGPoint(x: 730, y: 136)); ctx.addLine(to: CGPoint(x: 775, y: 126)); ctx.strokePath()

    drawPlane(ctx, 118, 114, 12, false, (0.16, 0.48, 0.98), (0.48, 0.74, 1.0), (0.08, 0.24, 0.62), 1.85)
    drawPlane(ctx, 842, 118, -12, true, (1.0, 0.56, 0.08), (1.0, 0.80, 0.36), (0.66, 0.28, 0.04), 1.85)
    drawTitleBlock(ctx, W, 122, 54, 92, 18)
    try saveCtx(ctx, bannerOutPath, "itch.io banner")
}
