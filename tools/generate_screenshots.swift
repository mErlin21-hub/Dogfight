#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Generates 4 crisp 1280x720 screenshots matching Dogfight Arena's live HTML5 Web Edition
// renderer (web/src/vectorRenderer.js, web/src/skyThemes.js, web/src/main.js).

let W: Int = 1280
let H: Int = 720
let WF: CGFloat = 1280
let HF: CGFloat = 720
let FOOTER_H: CGFloat = 66
let ARENA_H: CGFloat = HF - FOOTER_H
let GROUND_Y: CGFloat = ARENA_H - 5

let outDir: String = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "web/screenshots"
try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

struct SkyThemeSpec {
    let bands: [UInt32]
    let starCount: Int
    let starAlpha: CGFloat
    let hillColor: UInt32
    let groundColor: UInt32
    let groundEdgeColor: UInt32
    let cloudColor: UInt32
    let litHangars: Bool
    let brightTracers: Bool
    let id: String
}

let CLASSIC_COBALT = SkyThemeSpec(
    bands: [
        0x000000, 0x000010, 0x000020, 0x000030, 0x000041, 0x000051,
        0x000062, 0x000072, 0x000082, 0x000093, 0x0000a3, 0x0000b3,
        0x0000c4, 0x0000d4, 0x0000e4, 0x0000f5, 0x0311f5, 0x0921f5,
        0x1232f5, 0x1a43f5, 0x2254f6, 0x2a64f6, 0x3375f6, 0x3b86f7,
        0x4397f7, 0x4ca7f8,
    ],
    starCount: 64, starAlpha: 230.0 / 255.0,
    hillColor: 0x247029, groundColor: 0x75fa4c, groundEdgeColor: 0x47d129,
    cloudColor: 0xebf0f5, litHangars: false, brightTracers: false, id: "CLASSIC_COBALT"
)

let SUNSET_ACE = SkyThemeSpec(
    bands: [
        0x12061e, 0x1c0828, 0x280b30, 0x360f36, 0x46133a, 0x58173d,
        0x6c1b3d, 0x801f3b, 0x942437, 0xa82b31, 0xba342b, 0xca3f25,
        0xd84b20, 0xe2591d, 0xea681b, 0xf0781b, 0xf4881e, 0xf79725,
        0xf9a62f, 0xfab53c, 0xfbc34c, 0xfcd05d, 0xfddc70, 0xfee684,
        0xfeef9a, 0xfff5b2,
    ],
    starCount: 48, starAlpha: 166.0 / 255.0,
    hillColor: 0x2e1a1f, groundColor: 0x617a2e, groundEdgeColor: 0xb88f38,
    cloudColor: 0xffdbb8, litHangars: false, brightTracers: false, id: "SUNSET_ACE"
)

let NIGHT_PATROL = SkyThemeSpec(
    bands: [
        0x020308, 0x03050c, 0x040710, 0x050915, 0x060b1a, 0x070e20,
        0x081026, 0x0a132c, 0x0b1633, 0x0d193a, 0x0f1c41, 0x112048,
        0x132450, 0x152857, 0x172c5e, 0x1a3065, 0x1c356c, 0x1f3a73,
        0x223f7a, 0x254480, 0x284987, 0x2b4e8d, 0x2f5494, 0x335a9a,
        0x3760a0, 0x3b66a6,
    ],
    starCount: 96, starAlpha: 250.0 / 255.0,
    hillColor: 0x0d241a, groundColor: 0x1a4224, groundEdgeColor: 0x388547,
    cloudColor: 0x8fa3c7, litHangars: true, brightTracers: true, id: "NIGHT_PATROL"
)

let PLAYER_PRIMARY: [UInt32] = [0x297afa, 0xff8f14, 0x2ecc3d, 0xad4df5]
let PLAYER_HIGHLIGHT: [UInt32] = [0x7abdff, 0xffcc5c, 0x85f585, 0xdb9eff]
let PLAYER_SHADOW: [UInt32] = [0x143d9e, 0xa8470a, 0x12701c, 0x611f99]
let PLAYER_STRIPE: [UInt32] = [0xf0f5ff, 0xfff5d1, 0xf0ffe6, 0xfae8ff]

func cgColor(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xff) / 255.0
    let g = CGFloat((hex >> 8) & 0xff) / 255.0
    let b = CGFloat(hex & 0xff) / 255.0
    return CGColor(red: r, green: g, blue: b, alpha: alpha)
}

func nsColor(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> NSColor {
    let r = CGFloat((hex >> 16) & 0xff) / 255.0
    let g = CGFloat((hex >> 8) & 0xff) / 255.0
    let b = CGFloat(hex & 0xff) / 255.0
    return NSColor(red: r, green: g, blue: b, alpha: alpha)
}

func makeContext() -> CGContext {
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // Flip into top-left origin to match Canvas 2D coordinates 1:1.
    ctx.translateBy(x: 0, y: HF)
    ctx.scaleBy(x: 1, y: -1)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    return ctx
}

func savePNG(_ ctx: CGContext, _ filename: String) throws {
    guard let img = ctx.makeImage() else { fatalError("makeImage failed") }
    let rep = NSBitmapImageRep(cgImage: img)
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png failed") }
    let path = "\(outDir)/\(filename)"
    try png.write(to: URL(fileURLWithPath: path))
    print("WROTE \(path) (\(png.count) bytes)")
}

func roundRectPath(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
    let rr = min(r, min(w * 0.5, h * 0.5))
    ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: rr, cornerHeight: rr, transform: nil))
}

func drawText(_ ctx: CGContext, _ text: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat,
              color: UInt32, alpha: CGFloat = 1.0, align: Int = 0, weight: NSFont.Weight = .bold) {
    // align: 0=center, -1=left, 1=right
    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let font = NSFont.monospacedSystemFont(ofSize: size, weight: weight)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: nsColor(color, alpha),
    ]
    let ns = text as NSString
    let sz = ns.size(withAttributes: attrs)
    let dx: CGFloat = align == 0 ? x - sz.width * 0.5 : (align == 1 ? x - sz.width : x)
    let dy: CGFloat = y - sz.height * 0.5
    ns.draw(at: NSPoint(x: dx, y: dy), withAttributes: attrs)
    NSGraphicsContext.restoreGraphicsState()
}

func drawSky(_ ctx: CGContext, _ theme: SkyThemeSpec) {
    let bh = GROUND_Y / CGFloat(theme.bands.count)
    for (i, hex) in theme.bands.enumerated() {
        ctx.setFillColor(cgColor(hex))
        ctx.fill(CGRect(x: 0, y: CGFloat(i) * bh, width: WF, height: bh + 1.5))
    }
    var rng: Int32 = 0x7a6e3b91
    ctx.setFillColor(cgColor(0xffffff, theme.starAlpha))
    for _ in 0..<theme.starCount {
        rng ^= rng &<< 13
        rng ^= Int32(bitPattern: UInt32(bitPattern: rng) &>> 17)
        rng ^= rng &<< 5
        let u = UInt32(bitPattern: rng)
        let xf = CGFloat(u % 336) / 336.0
        let r = Int((u >> 10) % 128)
        let yRow = min(58, max(1, (0x400 / (r + 16)) - 6))
        let yf = CGFloat(yRow) / 256.0
        ctx.fill(CGRect(x: WF * xf, y: ARENA_H * yf, width: 2.2, height: 2.2))
    }
}

func drawWindsock(_ ctx: CGContext, _ poleX: CGFloat, _ baseY: CGFloat, _ windNorm: CGFloat) {
    let absW = abs(windNorm)
    let topY = baseY - 22
    ctx.setStrokeColor(cgColor(0xffffff, 0.9))
    ctx.setLineWidth(2)
    ctx.move(to: CGPoint(x: poleX, y: baseY + 1))
    ctx.addLine(to: CGPoint(x: poleX, y: topY))
    ctx.strokePath()

    let dir: CGFloat = windNorm >= 0 ? 1 : -1
    let flutter: CGFloat = 1.8 * absW
    let len: CGFloat = 10 + absW * 19
    let droop: CGFloat = 12 * (1 - min(1, absW * 1.15))
    for s in 0..<4 {
        let t0 = CGFloat(s) / 4.0
        let t1 = CGFloat(s + 1) / 4.0
        let x0 = poleX + dir * len * t0
        let x1 = poleX + dir * len * t1
        let d0 = (droop + flutter) * t0
        let d1 = (droop + flutter) * t1
        let h0 = 5.6 - t0 * 2.6
        let h1 = 5.6 - t1 * 2.6
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x0, y: topY + d0))
        ctx.addLine(to: CGPoint(x: x1, y: topY + d1))
        ctx.addLine(to: CGPoint(x: x1, y: topY + d1 + h1))
        ctx.addLine(to: CGPoint(x: x0, y: topY + d0 + h0))
        ctx.closePath()
        ctx.setFillColor(cgColor(s % 2 == 0 ? 0xff571f : 0xffffff))
        ctx.fillPath()
    }
}

func drawCloud(_ ctx: CGContext, _ cx: CGFloat, _ cy: CGFloat, _ cw: CGFloat, _ ch: CGFloat, _ hex: UInt32) {
    ctx.setFillColor(cgColor(hex, 0.96))
    let blobs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (0, 0, cw * 0.52, ch * 0.5),
        (-cw * 0.28, ch * 0.18, cw * 0.44, ch * 0.4),
        (cw * 0.27, ch * 0.12, cw * 0.46, ch * 0.41),
    ]
    for b in blobs {
        ctx.fillEllipse(in: CGRect(x: cx + b.0 - b.2, y: cy + b.1 - b.3, width: b.2 * 2, height: b.3 * 2))
    }
}

func drawAirfield(_ ctx: CGContext, _ theme: SkyThemeSpec, _ windNorm: CGFloat) {
    // Hills
    ctx.beginPath()
    ctx.move(to: CGPoint(x: 0, y: GROUND_Y))
    let maxH = ARENA_H * (48.0 / 256.0)
    for x in stride(from: 0, through: W + 18, by: 18) {
        let n = Double(x) / Double(W)
        let ry = maxH * CGFloat(0.6 + sin(n * .pi * 5) * 0.25 + sin(n * .pi * 11) * 0.12)
        ctx.addLine(to: CGPoint(x: CGFloat(x), y: GROUND_Y - ry))
    }
    ctx.addLine(to: CGPoint(x: WF, y: GROUND_Y))
    ctx.closePath()
    ctx.setFillColor(cgColor(theme.hillColor))
    ctx.fillPath()

    ctx.setFillColor(cgColor(theme.groundColor))
    ctx.fill(CGRect(x: 0, y: GROUND_Y, width: WF, height: HF - GROUND_Y))
    ctx.setFillColor(cgColor(theme.groundEdgeColor))
    ctx.fill(CGRect(x: 0, y: GROUND_Y, width: WF, height: 3))

    // Hangars
    let specs: [(CGFloat, CGFloat)] = [
        (0 / 336, 16 / 336), (152 / 336, 184 / 336), (320 / 336, 336 / 336)
    ]
    let hh = ARENA_H * (16.0 / 256.0)
    let wallCol: UInt32 = 0xe6e3cf
    let roofCol: UInt32 = 0x8a3317
    let doorCol: UInt32 = 0x471f0d
    for (i, sp) in specs.enumerated() {
        let x = WF * sp.0
        let hw = WF * (sp.1 - sp.0)
        let wt = GROUND_Y - hh
        let peak = wt - hh * 0.36
        ctx.setFillColor(cgColor(0x000000, 0.28))
        ctx.fill(CGRect(x: x - 3, y: GROUND_Y - 2, width: hw + 6, height: 5))
        ctx.setFillColor(cgColor(0x737570))
        ctx.fill(CGRect(x: x - 1, y: GROUND_Y - 4, width: hw + 2, height: 4))
        ctx.setFillColor(cgColor(wallCol))
        ctx.fill(CGRect(x: x, y: wt, width: hw, height: GROUND_Y - 4 - wt))

        ctx.setStrokeColor(cgColor(0x000000, 0.14))
        ctx.setLineWidth(1)
        var sx = x + 7
        while sx < x + hw - 3 {
            ctx.move(to: CGPoint(x: sx, y: wt + 2))
            ctx.addLine(to: CGPoint(x: sx, y: GROUND_Y - 4))
            ctx.strokePath()
            sx += 7
        }
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x, y: wt + 1))
        ctx.addLine(to: CGPoint(x: x + hw * 0.5, y: peak + 2))
        ctx.addLine(to: CGPoint(x: x + hw, y: wt + 1))
        ctx.closePath()
        ctx.setFillColor(cgColor(wallCol))
        ctx.fillPath()

        ctx.beginPath()
        ctx.move(to: CGPoint(x: x - 5, y: wt + 2))
        ctx.addLine(to: CGPoint(x: x + hw * 0.5, y: peak))
        ctx.addLine(to: CGPoint(x: x + hw + 5, y: wt + 2))
        ctx.closePath()
        ctx.setFillColor(cgColor(roofCol))
        ctx.fillPath()

        let dw = hw * 0.44
        let dh = hh * 0.6
        let dx = x + (hw - dw) * 0.5
        let dy = GROUND_Y - dh
        ctx.setFillColor(cgColor(doorCol))
        ctx.fill(CGRect(x: dx, y: dy, width: dw, height: dh))
        ctx.setStrokeColor(cgColor(0x382414))
        ctx.setLineWidth(1.4)
        ctx.stroke(CGRect(x: dx, y: dy, width: dw, height: dh))
        ctx.move(to: CGPoint(x: dx + dw * 0.5, y: dy))
        ctx.addLine(to: CGPoint(x: dx + dw * 0.5, y: GROUND_Y))
        ctx.strokePath()

        if i == 1 {
            ctx.setFillColor(cgColor(0x5c94c7, 0.75))
            for wx in [x + hw * 0.1, x + hw * 0.8] {
                ctx.fill(CGRect(x: wx, y: wt + hh * 0.28, width: hw * 0.1, height: hh * 0.22))
                ctx.setStrokeColor(cgColor(0x000000, 0.5))
                ctx.setLineWidth(1)
                ctx.stroke(CGRect(x: wx, y: wt + hh * 0.28, width: hw * 0.1, height: hh * 0.22))
            }
            drawWindsock(ctx, x + hw * 0.5, peak, windNorm)
        }
    }
}

func drawCanyon(_ ctx: CGContext, _ windNorm: CGFloat) {
    ctx.beginPath()
    ctx.move(to: CGPoint(x: 0, y: GROUND_Y))
    let maxH = ARENA_H * (64.0 / 256.0)
    for x in stride(from: 0, through: W + 24, by: 24) {
        let n = Double(x) / Double(W)
        let ry = maxH * CGFloat(0.48 + sin(n * .pi * 4 + 0.4) * 0.24 + cos(n * .pi * 9) * 0.14)
        ctx.addLine(to: CGPoint(x: CGFloat(x), y: GROUND_Y - ry))
    }
    ctx.addLine(to: CGPoint(x: WF, y: GROUND_Y))
    ctx.closePath()
    ctx.setFillColor(cgColor(0x5c3024, 0.85))
    ctx.fillPath()
    ctx.setFillColor(cgColor(0xad703d))
    ctx.fill(CGRect(x: 0, y: GROUND_Y, width: WF, height: HF - GROUND_Y))
    ctx.setFillColor(cgColor(0xdba35c))
    ctx.fill(CGRect(x: 0, y: GROUND_Y, width: WF, height: 3))

    let specs: [(CGFloat, CGFloat)] = [
        (0 / 336, 12 / 336), (156 / 336, 180 / 336), (324 / 336, 336 / 336)
    ]
    let hm = ARENA_H * (22.0 / 238.0)
    for (i, sp) in specs.enumerated() {
        let x = WF * sp.0
        let mw = WF * (sp.1 - sp.0)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x - 2, y: GROUND_Y))
        ctx.addLine(to: CGPoint(x: x + 1, y: GROUND_Y - hm))
        ctx.addLine(to: CGPoint(x: x + mw * 0.28, y: GROUND_Y - hm - 5))
        ctx.addLine(to: CGPoint(x: x + mw * 0.72, y: GROUND_Y - hm - 5))
        ctx.addLine(to: CGPoint(x: x + mw - 1, y: GROUND_Y - hm))
        ctx.addLine(to: CGPoint(x: x + mw + 2, y: GROUND_Y))
        ctx.closePath()
        ctx.setFillColor(cgColor(0x9e542e))
        ctx.fillPath()
        ctx.setFillColor(cgColor(0x66331f, 0.68))
        ctx.fill(CGRect(x: x + 2, y: GROUND_Y - hm * 0.34, width: mw - 4, height: 4))
        ctx.setFillColor(cgColor(0xcc804a, 0.7))
        ctx.fill(CGRect(x: x + 2, y: GROUND_Y - hm * 0.68, width: mw - 4, height: 4))
        ctx.setStrokeColor(cgColor(0x66331f))
        ctx.setLineWidth(1.6)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x - 2, y: GROUND_Y))
        ctx.addLine(to: CGPoint(x: x + 1, y: GROUND_Y - hm))
        ctx.addLine(to: CGPoint(x: x + mw * 0.28, y: GROUND_Y - hm - 5))
        ctx.addLine(to: CGPoint(x: x + mw * 0.72, y: GROUND_Y - hm - 5))
        ctx.addLine(to: CGPoint(x: x + mw - 1, y: GROUND_Y - hm))
        ctx.addLine(to: CGPoint(x: x + mw + 2, y: GROUND_Y))
        ctx.strokePath()
        if i == 1 { drawWindsock(ctx, x + mw * 0.5, GROUND_Y - hm - 5, windNorm) }
    }
}

func drawCarrier(_ ctx: CGContext, _ theme: SkyThemeSpec, _ windNorm: CGFloat) {
    ctx.beginPath()
    ctx.move(to: CGPoint(x: 0, y: HF))
    let waveBase = GROUND_Y - 12
    for x in stride(from: 0, through: W + 16, by: 16) {
        let wy = waveBase + CGFloat(sin(Double(x) * 0.03 + 1.2) * 3.5)
        ctx.addLine(to: CGPoint(x: CGFloat(x), y: wy))
    }
    ctx.addLine(to: CGPoint(x: WF, y: HF))
    ctx.closePath()
    ctx.setFillColor(cgColor(0x0d427a))
    ctx.fillPath()

    // Background Carrier Control Island
    let ix = WF * (150.0 / 336.0)
    let iw = WF * (36.0 / 336.0)
    let ih = ARENA_H * (38.0 / 238.0)
    ctx.setFillColor(cgColor(0x4d617a, 0.72))
    ctx.fill(CGRect(x: ix, y: GROUND_Y - ih, width: iw, height: ih))
    ctx.setStrokeColor(cgColor(0x29384d, 0.8))
    ctx.setLineWidth(1.8)
    ctx.stroke(CGRect(x: ix, y: GROUND_Y - ih, width: iw, height: ih))

    let brTop = GROUND_Y - ih * 0.72
    ctx.setFillColor(cgColor(0x7a8fa8, 0.76))
    ctx.fill(CGRect(x: ix - 10, y: brTop, width: iw + 20, height: 13))
    ctx.stroke(CGRect(x: ix - 10, y: brTop, width: iw + 20, height: 13))
    ctx.setFillColor(cgColor(theme.litHangars ? 0xffe05c : 0x388ac7, 0.9))
    for j in 0..<5 {
        let wx = ix - 5 + CGFloat(j) * ((iw + 10 - 14) / 4)
        ctx.fill(CGRect(x: wx, y: brTop + 4, width: 6, height: 5))
    }

    let mastX = ix + iw * 0.5
    let mastTop = GROUND_Y - ih - 22
    ctx.setStrokeColor(cgColor(0x29384d, 0.85))
    ctx.setLineWidth(2)
    ctx.move(to: CGPoint(x: mastX, y: GROUND_Y - ih))
    ctx.addLine(to: CGPoint(x: mastX, y: mastTop))
    ctx.strokePath()
    ctx.setFillColor(cgColor(0xffffff, 0.7))
    ctx.fill(CGRect(x: mastX - 11, y: mastTop - 2.5, width: 22, height: 4))
    drawWindsock(ctx, ix + iw * 0.2, GROUND_Y - ih, windNorm)

    ctx.setFillColor(cgColor(0x3d454f))
    ctx.fill(CGRect(x: 0, y: GROUND_Y, width: WF, height: HF - GROUND_Y))
    ctx.setFillColor(cgColor(0xe0b82e))
    ctx.fill(CGRect(x: 0, y: GROUND_Y, width: WF, height: 3))
    ctx.setFillColor(cgColor(0xffffff, 0.65))
    var dx: CGFloat = 18
    while dx < WF - 18 {
        ctx.fill(CGRect(x: dx, y: GROUND_Y + 5, width: 24, height: 3))
        dx += 52
    }
}

func drawPlane(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ angleDeg: CGFloat,
               _ playerID: Int, _ scale: CGFloat, _ engineRunning: Bool, _ teamPlay: Bool) {
    let idx = abs(playerID) % 4
    let angle = angleDeg * .pi / 180.0
    let facesRight = cos(angle) >= 0
    let upright: CGFloat = facesRight ? angle : (angle >= 0 ? angle - .pi : angle + .pi)
    let teamCol: UInt32 = (playerID % 2 == 0) ? 0x8ff5ff : 0xff523d

    ctx.saveGState()
    ctx.translateBy(x: x, y: y)
    ctx.rotate(by: -upright)
    ctx.scaleBy(x: facesRight ? scale : -scale, y: scale)

    // Undercarriage & wheel
    ctx.setStrokeColor(cgColor(0x12141a))
    ctx.setLineWidth(2.1)
    ctx.move(to: CGPoint(x: 11, y: 5)); ctx.addLine(to: CGPoint(x: 9, y: 15)); ctx.strokePath()
    ctx.move(to: CGPoint(x: 3, y: 5.5)); ctx.addLine(to: CGPoint(x: 9, y: 15)); ctx.strokePath()
    ctx.setStrokeColor(cgColor(0x754d29))
    ctx.setLineWidth(1.0)
    ctx.move(to: CGPoint(x: 11, y: 5)); ctx.addLine(to: CGPoint(x: 9, y: 15)); ctx.strokePath()
    ctx.move(to: CGPoint(x: 3, y: 5.5)); ctx.addLine(to: CGPoint(x: 9, y: 15)); ctx.strokePath()
    ctx.setFillColor(cgColor(0x1f2126))
    ctx.fillEllipse(in: CGRect(x: 4.5, y: 10.5, width: 9, height: 9))
    ctx.setStrokeColor(cgColor(0x12141a)); ctx.setLineWidth(1.2)
    ctx.strokeEllipse(in: CGRect(x: 4.5, y: 10.5, width: 9, height: 9))
    ctx.setFillColor(cgColor(PLAYER_STRIPE[idx]))
    ctx.fillEllipse(in: CGRect(x: 7, y: 13, width: 4, height: 4))

    // Tail skid
    ctx.setStrokeColor(cgColor(0x12141a)); ctx.setLineWidth(1.6)
    ctx.move(to: CGPoint(x: -22, y: 3)); ctx.addLine(to: CGPoint(x: -26, y: 8)); ctx.strokePath()

    // Rudder
    ctx.beginPath()
    ctx.move(to: CGPoint(x: -20, y: -1))
    ctx.addLine(to: CGPoint(x: -25.5, y: -11.5))
    ctx.addQuadCurve(to: CGPoint(x: -31, y: -6), control: CGPoint(x: -30, y: -12))
    ctx.addQuadCurve(to: CGPoint(x: -28.5, y: 1.5), control: CGPoint(x: -31.5, y: 0))
    ctx.closePath()
    ctx.setFillColor(cgColor(PLAYER_PRIMARY[idx])); ctx.fillPath()
    ctx.setFillColor(cgColor(teamPlay ? teamCol : PLAYER_STRIPE[idx]))
    ctx.fill(CGRect(x: -30, y: -7.5, width: 6, height: 3.5))
    ctx.setStrokeColor(cgColor(0x12141a)); ctx.setLineWidth(1.3)
    ctx.beginPath()
    ctx.move(to: CGPoint(x: -20, y: -1))
    ctx.addLine(to: CGPoint(x: -25.5, y: -11.5))
    ctx.addQuadCurve(to: CGPoint(x: -31, y: -6), control: CGPoint(x: -30, y: -12))
    ctx.addQuadCurve(to: CGPoint(x: -28.5, y: 1.5), control: CGPoint(x: -31.5, y: 0))
    ctx.closePath(); ctx.strokePath()

    // Elevator & lower wing
    roundRectPath(ctx, -29, -2, 10.5, 3.6, 1.8)
    ctx.setFillColor(cgColor(PLAYER_SHADOW[idx])); ctx.fillPath()
    roundRectPath(ctx, -29, -2, 10.5, 3.6, 1.8)
    ctx.setStrokeColor(cgColor(0x12141a)); ctx.setLineWidth(1.1); ctx.strokePath()

    roundRectPath(ctx, -6.5, 4, 20.5, 4.2, 2)
    ctx.setFillColor(cgColor(PLAYER_SHADOW[idx])); ctx.fillPath()
    roundRectPath(ctx, -6.5, 4, 20.5, 4.2, 2)
    ctx.setStrokeColor(cgColor(0x12141a)); ctx.setLineWidth(1.3); ctx.strokePath()

    // Fuselage
    func traceFuse() {
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 24, y: -4.8))
        ctx.addLine(to: CGPoint(x: 15, y: -6.4))
        ctx.addLine(to: CGPoint(x: 4, y: -5.6))
        ctx.addLine(to: CGPoint(x: -26, y: -1.8))
        ctx.addLine(to: CGPoint(x: -26, y: 2.8))
        ctx.addLine(to: CGPoint(x: 6, y: 6.2))
        ctx.addLine(to: CGPoint(x: 22.5, y: 5.2))
        ctx.addQuadCurve(to: CGPoint(x: 24, y: -4.8), control: CGPoint(x: 26.5, y: 0.2))
        ctx.closePath()
    }
    traceFuse()
    ctx.setFillColor(cgColor(PLAYER_PRIMARY[idx])); ctx.fillPath()
    ctx.setStrokeColor(cgColor(PLAYER_HIGHLIGHT[idx])); ctx.setLineWidth(1.6)
    ctx.move(to: CGPoint(x: 14, y: -5.4)); ctx.addLine(to: CGPoint(x: -24, y: -1.3)); ctx.strokePath()
    ctx.setFillColor(cgColor(teamPlay ? teamCol : PLAYER_STRIPE[idx]))
    roundRectPath(ctx, -17, -1.2, 13, 3.4, 1); ctx.fillPath()

    ctx.beginPath()
    ctx.move(to: CGPoint(x: 16.5, y: -6.2))
    ctx.addLine(to: CGPoint(x: 24, y: -4.8))
    ctx.addQuadCurve(to: CGPoint(x: 22.5, y: 5.2), control: CGPoint(x: 26.5, y: 0.2))
    ctx.addLine(to: CGPoint(x: 16.5, y: 5.6))
    ctx.closePath()
    ctx.setFillColor(cgColor(0xb8c2d1)); ctx.fillPath()
    traceFuse()
    ctx.setStrokeColor(cgColor(0x12141a)); ctx.setLineWidth(1.4); ctx.strokePath()

    // Gun, cockpit, helmet
    ctx.setFillColor(cgColor(0x292b33)); ctx.fill(CGRect(x: 13, y: -7.6, width: 11.5, height: 1.8))
    roundRectPath(ctx, -7.5, -6.8, 8.5, 3.8, 1.5); ctx.setFillColor(cgColor(0x241c17)); ctx.fillPath()
    ctx.setStrokeColor(cgColor(0xffffff, 0.85)); ctx.setLineWidth(1.3)
    ctx.move(to: CGPoint(x: 1, y: -5.4)); ctx.addLine(to: CGPoint(x: -1.4, y: -9)); ctx.strokePath()
    ctx.setFillColor(cgColor(0x754d29)); ctx.fillEllipse(in: CGRect(x: -5.6, y: -9.4, width: 5, height: 5))
    ctx.setFillColor(cgColor(0xe0f5ff)); ctx.fill(CGRect(x: -2.2, y: -7.6, width: 1.8, height: 1.3))

    // Struts & upper wing
    for sx in [-1.5, 10.5] as [CGFloat] {
        ctx.setStrokeColor(cgColor(0x12141a)); ctx.setLineWidth(2.2)
        ctx.move(to: CGPoint(x: sx, y: -11)); ctx.addLine(to: CGPoint(x: sx - 1.2, y: 4.5)); ctx.strokePath()
        ctx.setStrokeColor(cgColor(0x754d29)); ctx.setLineWidth(1.1)
        ctx.move(to: CGPoint(x: sx, y: -11)); ctx.addLine(to: CGPoint(x: sx - 1.2, y: 4.5)); ctx.strokePath()
    }
    roundRectPath(ctx, -4.5, -14.8, 22.5, 4.6, 2.2)
    ctx.setFillColor(cgColor(PLAYER_PRIMARY[idx])); ctx.fillPath()
    roundRectPath(ctx, -3.2, -14.2, 19.5, 1.5, 0.8)
    ctx.setFillColor(cgColor(PLAYER_HIGHLIGHT[idx])); ctx.fillPath()
    if teamPlay {
        ctx.setFillColor(cgColor(teamCol)); ctx.fill(CGRect(x: 10.5, y: -14.4, width: 4.5, height: 3.8))
    }
    roundRectPath(ctx, -4.5, -14.8, 22.5, 4.6, 2.2)
    ctx.setStrokeColor(cgColor(0x12141a)); ctx.setLineWidth(1.35); ctx.strokePath()

    // Spinner & prop
    ctx.beginPath()
    ctx.move(to: CGPoint(x: 24, y: -3.2)); ctx.addLine(to: CGPoint(x: 29, y: 0)); ctx.addLine(to: CGPoint(x: 24, y: 3.2))
    ctx.closePath()
    ctx.setFillColor(cgColor(PLAYER_HIGHLIGHT[idx])); ctx.fillPath()
    if engineRunning {
        ctx.setFillColor(cgColor(0xffffff, 0.62))
        ctx.fillEllipse(in: CGRect(x: 25.4, y: -10.5, width: 3.2, height: 21))
    } else {
        roundRectPath(ctx, 25.8, -10.5, 2.4, 21, 1)
        ctx.setFillColor(cgColor(0x241f1a)); ctx.fillPath()
    }
    ctx.restoreGState()
}

func drawBalloon(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ scale: CGFloat,
                 _ dir: CGFloat, _ isZep: Bool, _ hp: Int, _ maxHP: Int) {
    ctx.saveGState()
    ctx.translateBy(x: x, y: y)
    ctx.scaleBy(x: scale * dir, y: scale)
    if isZep {
        ctx.setFillColor(cgColor(0xbdc7d6))
        ctx.fillEllipse(in: CGRect(x: -54, y: -19, width: 108, height: 38))
        ctx.setFillColor(cgColor(0xebf2fa, 0.65))
        ctx.fillEllipse(in: CGRect(x: -46, y: -15, width: 92, height: 14))
        ctx.setFillColor(cgColor(0x6b758a, 0.6))
        ctx.fillEllipse(in: CGRect(x: -46, y: 5, width: 92, height: 11))
        ctx.setStrokeColor(cgColor(0x14171f, 0.35)); ctx.setLineWidth(1.1)
        for rx in [-28, -10, 8, 26] as [CGFloat] {
            ctx.move(to: CGPoint(x: rx, y: -17))
            ctx.addQuadCurve(to: CGPoint(x: rx, y: 17), control: CGPoint(x: rx + 4, y: 0))
            ctx.strokePath()
        }
        ctx.setFillColor(cgColor(0xd6382e, 0.9))
        ctx.fill(CGRect(x: 24, y: -14, width: 9, height: 28))

        ctx.beginPath()
        ctx.move(to: CGPoint(x: -36, y: -14)); ctx.addLine(to: CGPoint(x: -54, y: -27)); ctx.addLine(to: CGPoint(x: -52, y: -8))
        ctx.closePath(); ctx.setFillColor(cgColor(0x949eb3)); ctx.fillPath()
        ctx.beginPath()
        ctx.move(to: CGPoint(x: -36, y: 14)); ctx.addLine(to: CGPoint(x: -54, y: 26)); ctx.addLine(to: CGPoint(x: -52, y: 8))
        ctx.closePath(); ctx.setFillColor(cgColor(0x808a9e)); ctx.fillPath()

        ctx.setStrokeColor(cgColor(0x14171f)); ctx.setLineWidth(1.6)
        ctx.strokeEllipse(in: CGRect(x: -54, y: -19, width: 108, height: 38))
        roundRectPath(ctx, -14, 19, 28, 9, 3); ctx.setFillColor(cgColor(0x474d5c)); ctx.fillPath()
        ctx.setFillColor(cgColor(0xffe073))
        ctx.fill(CGRect(x: -8, y: 22, width: 3.5, height: 3))
        ctx.fill(CGRect(x: -1, y: 22, width: 3.5, height: 3))
        ctx.fill(CGRect(x: 6, y: 22, width: 3.5, height: 3))
        if hp < maxHP {
            let tw = CGFloat(maxHP) * 10 - 3
            let sx = -tw * 0.5
            for i in 0..<maxHP {
                ctx.setFillColor(cgColor(i < hp ? 0xfad129 : 0x000000, i < hp ? 1.0 : 0.45))
                ctx.fill(CGRect(x: sx + CGFloat(i) * 10, y: 33, width: 7, height: 4))
            }
        }
    } else {
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: -26, y: -16, width: 52, height: 32))
        ctx.clip()
        ctx.setFillColor(cgColor(0xe03d2e)); ctx.fill(CGRect(x: -26, y: -16, width: 52, height: 32))
        ctx.setFillColor(cgColor(0xfaebc2)); ctx.fill(CGRect(x: -8, y: -16, width: 16, height: 32))
        ctx.setFillColor(cgColor(0xffffff, 0.32)); ctx.fillEllipse(in: CGRect(x: -18, y: -12, width: 36, height: 9))
        ctx.restoreGState()

        ctx.beginPath()
        ctx.move(to: CGPoint(x: -18, y: -12)); ctx.addLine(to: CGPoint(x: -31, y: -21)); ctx.addLine(to: CGPoint(x: -28, y: -6))
        ctx.closePath(); ctx.setFillColor(cgColor(0xb82e24)); ctx.fillPath()
        ctx.beginPath()
        ctx.move(to: CGPoint(x: -18, y: 12)); ctx.addLine(to: CGPoint(x: -31, y: 20)); ctx.addLine(to: CGPoint(x: -28, y: 6))
        ctx.closePath(); ctx.setFillColor(cgColor(0xb82e24)); ctx.fillPath()

        ctx.setStrokeColor(cgColor(0x14171f)); ctx.setLineWidth(1.5)
        ctx.strokeEllipse(in: CGRect(x: -26, y: -16, width: 52, height: 32))
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: -7, y: 14)); ctx.addLine(to: CGPoint(x: -4, y: 25)); ctx.strokePath()
        ctx.move(to: CGPoint(x: 7, y: 14)); ctx.addLine(to: CGPoint(x: 4, y: 25)); ctx.strokePath()
        roundRectPath(ctx, -6, 24, 12, 8, 1.5); ctx.setFillColor(cgColor(0x996633)); ctx.fillPath()
        roundRectPath(ctx, -6, 24, 12, 8, 1.5); ctx.setStrokeColor(cgColor(0x14171f)); ctx.strokePath()
    }
    ctx.restoreGState()
}

func drawTracer(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ dx: CGFloat, _ dy: CGFloat, _ bright: Bool) {
    ctx.setStrokeColor(cgColor(bright ? 0xfff5a6 : 0xffffff, bright ? 1.0 : 0.88))
    ctx.setLineWidth(bright ? 3.2 : 2.2)
    ctx.move(to: CGPoint(x: x - dx, y: y - dy))
    ctx.addLine(to: CGPoint(x: x, y: y))
    ctx.strokePath()
    ctx.setFillColor(cgColor(0xffe66b))
    ctx.fillEllipse(in: CGRect(x: x - 3, y: y - 3, width: 6, height: 6))
}

func drawExplosion(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ pCol: UInt32) {
    ctx.setFillColor(cgColor(0xff1100, 0.72))
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    ctx.setStrokeColor(cgColor(pCol, 0.9)); ctx.setLineWidth(2.8)
    ctx.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    let r2 = r * 0.48
    ctx.setFillColor(cgColor(0xffee00, 0.94))
    ctx.fillEllipse(in: CGRect(x: x - r2, y: y - r2, width: r2 * 2, height: r2 * 2))
}

func drawFooter(_ ctx: CGContext, _ values: [Int], _ tags: [String], _ balloonDots: [Int]?) {
    let fracs: [CGFloat] = [0.095, 0.381, 0.619, 0.905]
    for i in 0..<4 {
        let cx = WF * fracs[i]
        let cy = ARENA_H + FOOTER_H * 0.44
        drawText(ctx, "\(values[i])", cx, cy, size: 38, color: 0xffffff)
        ctx.setFillColor(cgColor(PLAYER_PRIMARY[i]))
        ctx.fill(CGRect(x: cx - 28, y: ARENA_H + FOOTER_H - 18, width: 56, height: 4))
        if let dots = balloonDots {
            for k in 0..<5 {
                ctx.setFillColor(cgColor(k < dots[i] ? 0xffff00 : 0x000000, k < dots[i] ? 1.0 : 0.34))
                ctx.fillEllipse(in: CGRect(x: cx - 14 + CGFloat(k) * 7 - 2.6, y: ARENA_H + FOOTER_H - 8 - 2.6, width: 5.2, height: 5.2))
            }
        } else if !tags[i].isEmpty {
            drawText(ctx, tags[i], cx, ARENA_H + FOOTER_H - 7, size: 11, color: 0xffffff, alpha: 0.88)
        }
    }
}

func drawStatusPill(_ ctx: CGContext, _ text: String) {
    let tw: CGFloat = CGFloat(text.count) * 9.8 + 26
    let rx = WF - 16 - tw
    roundRectPath(ctx, rx, 12, tw, 28, 7)
    ctx.setFillColor(cgColor(0x000000, 0.62)); ctx.fillPath()
    drawText(ctx, text, rx + tw * 0.5, 26, size: 14, color: 0xffffff)
}

// ---------------------------------------------------------------------------
// 1. Classic Airfield Dogfight (Classic Cobalt)
// ---------------------------------------------------------------------------
do {
    let ctx = makeContext()
    drawSky(ctx, CLASSIC_COBALT)
    drawAirfield(ctx, CLASSIC_COBALT, -0.35)

    // Contrails & smoke puffs
    ctx.setFillColor(cgColor(0xffffff, 0.45))
    for i in 0..<6 {
        let r: CGFloat = 3.0 + CGFloat(i) * 0.5
        ctx.fillEllipse(in: CGRect(x: 255 - CGFloat(i) * 18 - r, y: 266 + CGFloat(i) * 6 - r, width: r * 2, height: r * 2))
    }
    ctx.setFillColor(cgColor(0x333338, 0.52))
    for i in 0..<4 {
        let r: CGFloat = 5.0 + CGFloat(i) * 2.5
        ctx.fillEllipse(in: CGRect(x: 960 + CGFloat(i) * 16 - r, y: 405 - CGFloat(i) * 8 - r, width: r * 2, height: r * 2))
    }

    drawExplosion(ctx, 915, 420, 38, PLAYER_PRIMARY[3])
    drawTracer(ctx, 465, 215, 22, -7, false)
    drawTracer(ctx, 560, 185, 22, -7, false)
    drawTracer(ctx, 790, 355, -22, 5, false)

    drawPlane(ctx, 310, 250, 20, 0, 1.25, true, false)
    drawPlane(ctx, 845, 340, 165, 1, 1.25, true, false)
    drawPlane(ctx, 640, 480, 10, 2, 1.2, true, false)
    drawPlane(ctx, 1070, 220, -162, 3, 1.22, false, false)

    drawCloud(ctx, 185, 210, 165, 52, CLASSIC_COBALT.cloudColor)
    drawCloud(ctx, 540, 265, 190, 58, CLASSIC_COBALT.cloudColor)
    drawCloud(ctx, 985, 195, 155, 48, CLASSIC_COBALT.cloudColor)
    drawCloud(ctx, 1130, 315, 175, 54, CLASSIC_COBALT.cloudColor)

    drawFooter(ctx, [9, 8, 10, 7], ["", "ACE", "BOT", "EASY"], nil)
    try savePNG(ctx, "01-airfield-dogfight.png")
}

// ---------------------------------------------------------------------------
// 2. Twin Peaks Canyon — Sunset Ace + Balloons & 3-HP Armored Zeppelin
// ---------------------------------------------------------------------------
do {
    let ctx = makeContext()
    drawSky(ctx, SUNSET_ACE)
    drawCanyon(ctx, 0.28)

    drawBalloon(ctx, 675, 165, 1.22, 1, true, 2, 3)
    drawBalloon(ctx, 290, 325, 1.15, 1, false, 1, 1)
    drawBalloon(ctx, 1020, 290, 1.15, -1, false, 1, 1)
    drawBalloon(ctx, 860, 415, 1.12, 1, false, 1, 1)

    drawExplosion(ctx, 435, 240, 30, 0xeb472e)
    drawTracer(ctx, 560, 195, 22, -6, false)
    drawTracer(ctx, 960, 320, 20, -10, false)

    drawPlane(ctx, 465, 232, 16, 0, 1.25, true, false)
    drawPlane(ctx, 910, 355, 28, 1, 1.22, true, false)
    drawPlane(ctx, 1120, 185, 172, 2, 1.18, true, false)
    drawPlane(ctx, 175, 420, 22, 3, 1.2, true, false)

    drawCloud(ctx, 210, 195, 150, 46, SUNSET_ACE.cloudColor)
    drawCloud(ctx, 1090, 250, 165, 50, SUNSET_ACE.cloudColor)

    drawText(ctx, "+3 ZEP", 675, 110, size: 22, color: 0xffe04c)
    drawText(ctx, "+1 LIFE!", 465, 182, size: 26, color: 0x75ff59)

    drawFooter(ctx, [11, 9, 10, 8], ["", "", "", ""], [2, 4, 1, 3])
    try savePNG(ctx, "02-canyon-balloons.png")
}

// ---------------------------------------------------------------------------
// 3. Open Sea Carrier — Night Patrol + 2v2 Teams + Dynamic Wind
// ---------------------------------------------------------------------------
do {
    let ctx = makeContext()
    drawSky(ctx, NIGHT_PATROL)
    drawCarrier(ctx, NIGHT_PATROL, 0.72)

    // Dynamic Wind streaks
    ctx.setStrokeColor(cgColor(0xffffff, 0.24))
    ctx.setLineWidth(1.8)
    for i in 0..<14 {
        let sx = CGFloat((i * 173 + 60) % W)
        let sy = ARENA_H * (0.12 + CGFloat((i * 19) % 66) / 100.0)
        ctx.move(to: CGPoint(x: sx - 36, y: sy))
        ctx.addLine(to: CGPoint(x: sx, y: sy))
        ctx.strokePath()
    }

    drawTracer(ctx, 430, 258, 30, -4, true)
    drawTracer(ctx, 540, 244, 30, -4, true)
    drawTracer(ctx, 895, 315, -30, -6, true)
    drawTracer(ctx, 790, 300, -30, -6, true)
    drawExplosion(ctx, 705, 360, 26, PLAYER_PRIMARY[1])

    drawPlane(ctx, 320, 270, 8, 0, 1.25, true, true)
    drawPlane(ctx, 985, 330, 170, 1, 1.25, true, true)
    drawPlane(ctx, 220, 445, 22, 2, 1.2, true, true)
    drawPlane(ctx, 1085, 195, -162, 3, 1.2, true, true)

    drawCloud(ctx, 250, 175, 160, 48, NIGHT_PATROL.cloudColor)
    drawCloud(ctx, 960, 220, 180, 52, NIGHT_PATROL.cloudColor)

    drawStatusPill(ctx, "WIND ▶▶▶")
    drawFooter(ctx, [8, 7, 9, 6], ["T1", "T2·ACE", "T1·BOT", "T2·EASY"], nil)
    try savePNG(ctx, "03-carrier-night.png")
}

// ---------------------------------------------------------------------------
// 4. Pilot Assignment Lobby
// ---------------------------------------------------------------------------
do {
    let ctx = makeContext()
    drawSky(ctx, CLASSIC_COBALT)
    drawAirfield(ctx, CLASSIC_COBALT, -0.3)
    drawCloud(ctx, 185, 210, 165, 52, CLASSIC_COBALT.cloudColor)
    drawCloud(ctx, 1015, 240, 175, 54, CLASSIC_COBALT.cloudColor)
    drawFooter(ctx, [10, 10, 10, 10], ["T1", "T2", "T1·ACE", "T2·BOT"], nil)

    let pw: CGFloat = 740
    let ph: CGFloat = 560
    let left = (WF - pw) * 0.5
    let top = (HF - ph) * 0.5 - 10
    roundRectPath(ctx, left, top, pw, ph, 14)
    ctx.setFillColor(cgColor(0x05070e, 0.90)); ctx.fillPath()
    roundRectPath(ctx, left, top, pw, ph, 14)
    ctx.setStrokeColor(cgColor(0xffffff, 0.78)); ctx.setLineWidth(2.5); ctx.strokePath()

    drawText(ctx, "PILOT ASSIGNMENT", left + 30, top + 40, size: 28, color: 0xffff00, align: -1)
    drawText(ctx, "1 GAMEPAD · PRESS A", left + pw - 30, top + 40, size: 14, color: 0x73ff73, align: 1)

    let seats: [(String, String, String, String)] = [
        ("P1", "T1", "KEYS (A/D/W)", "W:3"),
        ("P2", "T2", "GAMEPAD 1", "W:2"),
        ("P3", "T1", "AI BOT · ACE", ""),
        ("P4", "T2", "AI BOT · NORMAL", ""),
    ]
    var rowY = top + 82
    let rowH: CGFloat = 36
    for i in 0..<4 {
        let s = seats[i]
        ctx.setFillColor(cgColor(PLAYER_PRIMARY[i]))
        ctx.fillEllipse(in: CGRect(x: left + 36, y: rowY - 9, width: 16, height: 16))
        drawText(ctx, s.0, left + 62, rowY, size: 19, color: PLAYER_PRIMARY[i], align: -1)

        let tidCol: UInt32 = (i % 2 == 0) ? 0x8ff5ff : 0xff6b47
        roundRectPath(ctx, left + 100, rowY - 11, 36, 20, 4)
        ctx.setFillColor(cgColor(tidCol)); ctx.fillPath()
        drawText(ctx, s.1, left + 118, rowY - 0.5, size: 13, color: 0x000000)

        drawText(ctx, s.2, left + 150, rowY, size: 19, color: 0xffffff, align: -1)
        if !s.3.isEmpty {
            drawText(ctx, s.3, left + pw - 34, rowY, size: 19, color: 0xffff00, align: 1)
        }
        rowY += rowH
    }

    rowY += 10
    let opts: [(String, String)] = [
        ("MODE (M)", "10 LIVES"),
        ("MAP (B)", "CLASSIC AIRFIELD"),
        ("BALLOONS (G)", "ON (+1 LIFE / 5 PTS)"),
        ("RULES (N)", "DYNAMIC WIND"),
        ("TEAMS (T)", "2V2 (BLU+GRN vs ORG+PRP)"),
        ("SKY (V)", "CLASSIC COBALT"),
        ("AUDIO", "ON"),
    ]
    for opt in opts {
        drawText(ctx, opt.0, left + 34, rowY, size: 16, color: 0xffffff, alpha: 0.65, align: -1)
        drawText(ctx, opt.1, left + 195, rowY, size: 18, color: 0xffffff, align: -1)
        rowY += rowH
    }

    let btnX = left + 28
    let btnY = top + ph - 62
    let btnW = pw - 56
    let btnH: CGFloat = 44
    roundRectPath(ctx, btnX, btnY, btnW, btnH, 8)
    ctx.setFillColor(cgColor(0x75ff4c)); ctx.fillPath()
    roundRectPath(ctx, btnX, btnY, btnW, btnH, 8)
    ctx.setStrokeColor(cgColor(0xffffff)); ctx.setLineWidth(2.5); ctx.strokePath()
    drawText(ctx, "START MATCH (SPACE)", btnX + btnW * 0.5, btnY + btnH * 0.5 + 1, size: 22, color: 0x000000)

    try savePNG(ctx, "04-lobby-setup.png")
}

// ---------------------------------------------------------------------------
// 5. GitHub README Official Trailer Poster (1280x720)
// ---------------------------------------------------------------------------
do {
    let ctx = makeContext()
    drawSky(ctx, SUNSET_ACE)
    drawAirfield(ctx, SUNSET_ACE, 0.35)

    // Soft clouds framing the action
    drawCloud(ctx, 160, 145, 165, 50, SUNSET_ACE.cloudColor)
    drawCloud(ctx, 1110, 275, 175, 54, SUNSET_ACE.cloudColor)
    drawCloud(ctx, 520, 120, 145, 44, SUNSET_ACE.cloudColor)

    // Armored Zeppelin & Barrage Balloon
    drawBalloon(ctx, 945, 165, 1.25, -1, true, 3, 3)
    drawBalloon(ctx, 220, 290, 1.15, 1, false, 1, 1)

    // Explosion & tracers framing the edges (center left clear for play button)
    drawExplosion(ctx, 1065, 405, 36, 0xeb472e)
    drawTracer(ctx, 275, 168, 26, 6, true)
    drawTracer(ctx, 370, 192, 26, 6, true)
    drawTracer(ctx, 945, 435, -26, -7, true)
    drawTracer(ctx, 855, 412, -26, -7, true)

    // Contrails behind lead planes
    ctx.setFillColor(cgColor(0xffffff, 0.42))
    for i in 0..<6 {
        let r: CGFloat = 3.0 + CGFloat(i) * 0.6
        ctx.fillEllipse(in: CGRect(x: 112 - CGFloat(i) * 16 - r, y: 122 - CGFloat(i) * 4 - r, width: r * 2, height: r * 2))
    }

    // 4 biplanes framing the edges
    drawPlane(ctx, 165, 138, 14, 0, 1.35, true, true)       // P1 Blue upper-left
    drawPlane(ctx, 1090, 470, -166, 1, 1.35, true, true)    // P2 Orange lower-right
    drawPlane(ctx, 185, 485, -18, 2, 1.3, true, true)       // P3 Green lower-left
    drawPlane(ctx, 1135, 190, 168, 3, 1.28, true, true)     // P4 Purple upper-right

    // Subtle dark scrim across full frame for crisp poster contrast
    ctx.setFillColor(cgColor(0x050812, 0.36))
    ctx.fill(CGRect(x: 0, y: 0, width: WF, height: HF))

    // Stronger dark gradient band at bottom for title/CTA legibility
    let cs = CGColorSpaceCreateDeviceRGB()
    let gradColors = [
        cgColor(0x04060e, 0.0),
        cgColor(0x04060e, 0.72),
        cgColor(0x04060e, 0.88),
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: gradColors, locations: [0.0, 0.62, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 460), end: CGPoint(x: 0, y: HF), options: [])
    }

    // Top-center pill
    let pillText = "OFFICIAL GAMEPLAY TRAILER · 0:36 · 1080p 60 FPS"
    let pillW: CGFloat = 468
    let pillH: CGFloat = 38
    let pillX = (WF - pillW) * 0.5
    let pillY: CGFloat = 34
    roundRectPath(ctx, pillX, pillY, pillW, pillH, 19)
    ctx.setFillColor(cgColor(0x050812, 0.74)); ctx.fillPath()
    roundRectPath(ctx, pillX, pillY, pillW, pillH, 19)
    ctx.setStrokeColor(cgColor(0xffffff, 0.38)); ctx.setLineWidth(1.5); ctx.strokePath()
    drawText(ctx, pillText, WF * 0.5, pillY + pillH * 0.5 + 0.5, size: 15, color: 0xffffff, weight: .bold)

    // Dead-center YouTube-style red Play button (140x96)
    let btnW: CGFloat = 140
    let btnH: CGFloat = 96
    let btnX = (WF - btnW) * 0.5
    let btnY = (HF - btnH) * 0.5 - 12

    // Soft drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 28, color: cgColor(0x000000, 0.62))
    roundRectPath(ctx, btnX, btnY, btnW, btnH, 22)
    ctx.setFillColor(cgColor(0xe62117)); ctx.fillPath()
    ctx.restoreGState()

    roundRectPath(ctx, btnX, btnY, btnW, btnH, 22)
    ctx.setStrokeColor(cgColor(0xffffff, 0.28)); ctx.setLineWidth(2.0); ctx.strokePath()

    // Centered white right-pointing triangle (42x48, slightly optically shifted right)
    let triW: CGFloat = 42
    let triH: CGFloat = 48
    let triCX = WF * 0.5 + 4
    let triCY = btnY + btnH * 0.5
    ctx.beginPath()
    ctx.move(to: CGPoint(x: triCX - triW * 0.5, y: triCY - triH * 0.5))
    ctx.addLine(to: CGPoint(x: triCX + triW * 0.5, y: triCY))
    ctx.addLine(to: CGPoint(x: triCX - triW * 0.5, y: triCY + triH * 0.5))
    ctx.closePath()
    ctx.setFillColor(cgColor(0xffffff)); ctx.fillPath()

    // Bottom-center title & CTA
    drawText(ctx, "DOGFIGHT ARENA", WF * 0.5 + 2, 608 + 3, size: 54, color: 0x000000, alpha: 0.7, weight: .heavy)
    drawText(ctx, "DOGFIGHT ARENA", WF * 0.5, 608, size: 54, color: 0xffffff, weight: .heavy)
    drawText(ctx, "1–4 PLAYER BIPLANE COMBAT · CLICK TO WATCH ON YOUTUBE", WF * 0.5, 660, size: 18, color: 0xffd95a, weight: .bold)

    try savePNG(ctx, "trailer-poster.png")
}
