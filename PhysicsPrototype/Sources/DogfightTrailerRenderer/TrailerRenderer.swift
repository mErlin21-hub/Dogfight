import AppKit
import CoreGraphics
import DogfightPhysics
import Foundation

struct TrailerSkyTheme {
    let id: String
    let bands: [UInt32]
    let starCount: Int
    let starAlpha: CGFloat
    let hillColor: UInt32
    let groundColor: UInt32
    let groundEdgeColor: UInt32
    let cloudColor: UInt32
    let litHangars: Bool
    let brightTracers: Bool

    static let classicCobalt = TrailerSkyTheme(
        id: "CLASSIC_COBALT",
        bands: [
            0x000000, 0x000010, 0x000020, 0x000030, 0x000041, 0x000051,
            0x000062, 0x000072, 0x000082, 0x000093, 0x0000a3, 0x0000b3,
            0x0000c4, 0x0000d4, 0x0000e4, 0x0000f5, 0x0311f5, 0x0921f5,
            0x1232f5, 0x1a43f5, 0x2254f6, 0x2a64f6, 0x3375f6, 0x3b86f7,
            0x4397f7, 0x4ca7f8,
        ],
        starCount: 64, starAlpha: 230.0 / 255.0,
        hillColor: 0x247029, groundColor: 0x75fa4c, groundEdgeColor: 0x47d129,
        cloudColor: 0xebf0f5, litHangars: false, brightTracers: false
    )

    static let sunsetAce = TrailerSkyTheme(
        id: "SUNSET_ACE",
        bands: [
            0x12061e, 0x1c0828, 0x280b30, 0x360f36, 0x46133a, 0x58173d,
            0x6c1b3d, 0x801f3b, 0x942437, 0xa82b31, 0xba342b, 0xca3f25,
            0xd84b20, 0xe2591d, 0xea681b, 0xf0781b, 0xf4881e, 0xf79725,
            0xf9a62f, 0xfab53c, 0xfbc34c, 0xfcd05d, 0xfddc70, 0xfee684,
            0xfeef9a, 0xfff5b2,
        ],
        starCount: 48, starAlpha: 166.0 / 255.0,
        hillColor: 0x2e1a1f, groundColor: 0x617a2e, groundEdgeColor: 0xb88f38,
        cloudColor: 0xffdbb8, litHangars: false, brightTracers: false
    )

    static let stormFront = TrailerSkyTheme(
        id: "STORM_FRONT",
        bands: [
            0x0b0e14, 0x0e121a, 0x121720, 0x161c27, 0x1a212e, 0x1e2635,
            0x222c3c, 0x273243, 0x2b384a, 0x303e51, 0x354458, 0x3a4a5f,
            0x3f5166, 0x45586d, 0x4a5e74, 0x50657b, 0x566c82, 0x5c7389,
            0x637a90, 0x6a8197, 0x71899e, 0x7890a4, 0x8098ab, 0x88a0b2,
            0x90a8b9, 0x98b0c0,
        ],
        starCount: 24, starAlpha: 90.0 / 255.0,
        hillColor: 0x1f332b, groundColor: 0x3d753d, groundEdgeColor: 0x619961,
        cloudColor: 0x808fa3, litHangars: false, brightTracers: false
    )

    static let nightPatrol = TrailerSkyTheme(
        id: "NIGHT_PATROL",
        bands: [
            0x020308, 0x03050c, 0x040710, 0x050915, 0x060b1a, 0x070e20,
            0x081026, 0x0a132c, 0x0b1633, 0x0d193a, 0x0f1c41, 0x112048,
            0x132450, 0x152857, 0x172c5e, 0x1a3065, 0x1c356c, 0x1f3a73,
            0x223f7a, 0x254480, 0x284987, 0x2b4e8d, 0x2f5494, 0x335a9a,
            0x3760a0, 0x3b66a6,
        ],
        starCount: 96, starAlpha: 250.0 / 255.0,
        hillColor: 0x0d241a, groundColor: 0x1a4224, groundEdgeColor: 0x388547,
        cloudColor: 0x8fa3c7, litHangars: true, brightTracers: true
    )
}

struct TrailerParticle {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var age: Double
    var life: Double
    var size: Double
    var color: UInt32
    var isDebris: Bool
}

struct TrailerCallout {
    var x: Double
    var y: Double
    var age: Double
    var life: Double
    var text: String
    var color: UInt32
}

struct TrailerCloud {
    var x: Double
    var y: Double
    var speed: Double
    var w: Double
    var h: Double
}

struct PlaneSnapshot {
    let playerID: Int
    let x: Double
    let y: Double
    let angle: Double
    let isAlive: Bool
    let engineRunning: Bool
    let explodingCounter: Int
    let explodingHeading: Int
    let lives: Int
    let balloonPoints: Int
    let isExploding: Bool
}

struct BulletSnapshot {
    let x: Double
    let y: Double
    let vx: Double
    let vy: Double
}

struct BalloonSnapshot {
    let id: Int
    let x: Double
    let y: Double
    let vx: Double
    let hp: Int
    let maxHP: Int
    let isZeppelin: Bool
}

struct FrameSnapshot {
    let theme: TrailerSkyTheme
    let map: ArenaMap
    let teamPlay: Bool
    let balloonsEnabled: Bool
    let windEnabled: Bool
    let windNorm: Double
    let socksPhase: Double
    let pulsePhase: Double
    let lightningAlpha: Double
    let shakeX: Double
    let shakeY: Double
    let planes: [PlaneSnapshot]
    let bullets: [BulletSnapshot]
    let balloons: [BalloonSnapshot]
    let clouds: [TrailerCloud]
    let particles: [TrailerParticle]
    let callouts: [TrailerCallout]
    let botTags: [String]
    let globalTime: Double
    let sceneTime: Double
    let sceneDuration: Double
    let sceneIndex: Int
    let titleHeadline: String
    let titleSub: String
    let fadeAlpha: Double
}

enum TrailerRenderer {
    static let playerPrimary: [UInt32] = [0x297afa, 0xff8f14, 0x2ecc3d, 0xad4df5]
    static let playerHighlight: [UInt32] = [0x7abdff, 0xffcc5c, 0x85f585, 0xdb9eff]
    static let playerShadow: [UInt32] = [0x143d9e, 0xa8470a, 0x12701c, 0x611f99]
    static let playerStripe: [UInt32] = [0xf0f5ff, 0xfff5d1, 0xf0ffe6, 0xfae8ff]

    private static func cg(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
        CGColor(
            red: CGFloat((hex >> 16) & 0xff) / 255.0,
            green: CGFloat((hex >> 8) & 0xff) / 255.0,
            blue: CGFloat(hex & 0xff) / 255.0,
            alpha: alpha
        )
    }

    private static func nsc(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> NSColor {
        NSColor(
            red: CGFloat((hex >> 16) & 0xff) / 255.0,
            green: CGFloat((hex >> 8) & 0xff) / 255.0,
            blue: CGFloat(hex & 0xff) / 255.0,
            alpha: alpha
        )
    }

    private static func rr(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
        let rad = min(r, min(w * 0.5, h * 0.5))
        ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: rad, cornerHeight: rad, transform: nil))
    }

    private static func drawText(_ ctx: CGContext, _ text: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat,
                                 color: UInt32, alpha: CGFloat = 1.0, align: Int = 0, weight: NSFont.Weight = .bold, shadow: Bool = false) {
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        var attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: size, weight: weight),
            .foregroundColor: nsc(color, alpha),
        ]
        if shadow {
            let sh = NSShadow()
            sh.shadowColor = NSColor.black.withAlphaComponent(0.75 * alpha)
            sh.shadowBlurRadius = max(4, size * 0.1)
            sh.shadowOffset = NSSize(width: 0, height: max(2, size * 0.06))
            attrs[.shadow] = sh
        }
        let ns = text as NSString
        let sz = ns.size(withAttributes: attrs)
        let dx: CGFloat = align == 0 ? x - sz.width * 0.5 : (align == 1 ? x - sz.width : x)
        ns.draw(at: NSPoint(x: dx, y: y - sz.height * 0.5), withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()
    }

    static func renderFrame(_ ctx: CGContext, snap: FrameSnapshot, width: CGFloat, height: CGFloat, coverMode: Bool = false) {
        ctx.saveGState()
        // Flip into top-left origin matching Canvas 2D
        ctx.translateBy(x: 0, y: height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let footerH: CGFloat = coverMode ? 0 : max(62, height * 0.09)
        let arenaH = height - footerH
        let groundY = arenaH - max(4, height * 0.007)

        ctx.saveGState()
        ctx.translateBy(x: CGFloat(snap.shakeX) * (height / 720.0), y: CGFloat(snap.shakeY) * (height / 720.0))

        // Sky
        let bh = groundY / CGFloat(snap.theme.bands.count)
        for (i, hex) in snap.theme.bands.enumerated() {
            ctx.setFillColor(cg(hex))
            ctx.fill(CGRect(x: 0, y: CGFloat(i) * bh, width: width, height: bh + 1.5))
        }
        var rng: Int32 = 0x7a6e3b91
        ctx.setFillColor(cg(0xffffff, snap.theme.starAlpha))
        for _ in 0..<snap.theme.starCount {
            rng ^= rng &<< 13
            rng ^= Int32(bitPattern: UInt32(bitPattern: rng) &>> 17)
            rng ^= rng &<< 5
            let u = UInt32(bitPattern: rng)
            let xf = CGFloat(u % 336) / 336.0
            let r = Int((u >> 10) % 128)
            let yRow = min(58, max(1, (0x400 / (r + 16)) - 6))
            let yf = CGFloat(yRow) / 256.0
            let ss = max(2.0, width * 0.0018)
            ctx.fill(CGRect(x: width * xf, y: arenaH * yf, width: ss, height: ss))
        }

        if snap.lightningAlpha > 0.01 {
            ctx.setFillColor(cg(0xffffff, CGFloat(snap.lightningAlpha * 0.45)))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: arenaH))
        }

        drawTerrainAndObstacles(ctx, width, height, arenaH, groundY, snap)

        let xScale = Double(width) / 1920.0
        let spriteW = max(48.0, Double(width) * (19.0 / 336.0))
        let spriteH = spriteW * (54.0 / 68.0)
        let runwayCenterY = Double(groundY) - max(12.0, spriteH * 0.28)
        let ceilingY = Double(arenaH) * (16.0 / 238.0)
        let altScale = (runwayCenterY - ceilingY) / 900.0

        // Particles behind planes
        for p in snap.particles {
            let prog = p.age / max(0.001, p.life)
            let alpha = CGFloat(max(0, min(1, (1.0 - prog) * (p.isDebris ? 0.9 : 0.56))))
            let sx = CGFloat(p.x * xScale)
            let sy = CGFloat(runwayCenterY - (p.y - 90.0) * altScale)
            let r = CGFloat(p.size * 0.5 * (Double(width) / 1280.0))
            ctx.setFillColor(cg(p.color, alpha))
            if p.isDebris {
                ctx.fill(CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2))
            } else {
                ctx.fillEllipse(in: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2))
            }
        }

        // Balloons & Zeppelins
        let bScale = CGFloat(max(0.75, Double(width) / 1200.0))
        for b in snap.balloons {
            let sx = CGFloat(b.x * xScale)
            let sy = CGFloat(runwayCenterY - (b.y - 90.0) * altScale)
            drawBalloon(ctx, b, sx, sy, bScale, snap.pulsePhase)
        }

        // Planes
        let pScale = CGFloat(max(0.75, spriteW / 64.0))
        for p in snap.planes {
            let sx = CGFloat(p.x * xScale)
            let sy = CGFloat(runwayCenterY - (p.y - 90.0) * altScale)
            if p.isAlive {
                drawPlane(ctx, sx, sy, p.angle, p.playerID, pScale, p.engineRunning, snap.teamPlay, snap.pulsePhase)
            } else if p.isExploding {
                drawExplosion(ctx, sx, sy, p.explodingCounter, p.explodingHeading, playerPrimary[p.playerID % 4], CGFloat(width / 1280.0))
            }
        }

        // Bullets
        let trScale = CGFloat(width / 1280.0)
        for b in snap.bullets {
            let sx = CGFloat(b.x * xScale)
            let sy = CGFloat(runwayCenterY - (b.y - 90.0) * altScale)
            let tLen: CGFloat = (snap.theme.brightTracers ? 26 : 16) * trScale
            let sgnX: CGFloat = b.vx >= 0 ? 1 : -1
            let sgnY: CGFloat = b.vy >= 0 ? 1 : -1
            ctx.setStrokeColor(cg(snap.theme.brightTracers ? 0xfff5a6 : 0xffffff, snap.theme.brightTracers ? 1.0 : 0.88))
            ctx.setLineWidth((snap.theme.brightTracers ? 3.2 : 2.2) * trScale)
            ctx.move(to: CGPoint(x: sx - sgnX * tLen, y: sy + sgnY * 4 * trScale))
            ctx.addLine(to: CGPoint(x: sx, y: sy))
            ctx.strokePath()
            ctx.setFillColor(cg(0xffe66b))
            let br: CGFloat = 2.8 * trScale
            ctx.fillEllipse(in: CGRect(x: sx - br, y: sy - br, width: br * 2, height: br * 2))
        }

        // Dynamic Wind streaks
        if snap.windEnabled {
            let aw = abs(snap.windNorm)
            if aw > 0.14 {
                let sLen = CGFloat((16 + aw * 34) * (Double(width) / 1280.0))
                let dir: CGFloat = snap.windNorm < 0 ? -1 : 1
                ctx.setStrokeColor(cg(0xffffff, CGFloat(0.10 + aw * 0.24)))
                ctx.setLineWidth(1.8 * trScale)
                for i in 0..<12 {
                    let spd = (0.14 + aw * 0.42) * (0.8 + Double(i % 4) * 0.12)
                    var rawX = (Double(i) * 0.17 + snap.pulsePhase * (snap.windNorm < 0 ? -spd : spd)).truncatingRemainder(dividingBy: 1.0)
                    if rawX < 0 { rawX += 1.0 }
                    let sx = width * CGFloat(rawX)
                    let sy = arenaH * CGFloat(0.10 + Double((i * 19) % 66) / 100.0)
                    ctx.move(to: CGPoint(x: sx - dir * sLen, y: sy))
                    ctx.addLine(to: CGPoint(x: sx, y: sy))
                    ctx.strokePath()
                }
            }
        }

        // Occluding clouds
        for cl in snap.clouds {
            drawCloud(ctx, width * CGFloat(cl.x), arenaH * CGFloat(cl.y), width * CGFloat(cl.w), arenaH * CGFloat(cl.h), snap.theme.cloudColor)
        }

        // Storm lightning plane silhouettes inside clouds
        if snap.lightningAlpha > 0.28 {
            ctx.setFillColor(cg(0x000000, CGFloat(snap.lightningAlpha * 0.72)))
            for p in snap.planes where p.isAlive {
                let nx = p.x / 1920.0
                let ny = 0.88 - ((p.y - 90.0) / 900.0) * 0.81
                let inside = snap.clouds.contains { abs(nx - $0.x) <= $0.w * 0.62 && abs(ny - $0.y) <= $0.h * 0.6 }
                if inside {
                    let sx = CGFloat(p.x * xScale)
                    let sy = CGFloat(runwayCenterY - (p.y - 90.0) * altScale)
                    let rw = CGFloat(spriteW * 0.34)
                    let rh = CGFloat(spriteH * 0.16)
                    ctx.fillEllipse(in: CGRect(x: sx - rw, y: sy - rh, width: rw * 2, height: rh * 2))
                }
            }
        }

        // Floating callouts
        for c in snap.callouts {
            let prog = c.age / max(0.001, c.life)
            let alpha = CGFloat(max(0, min(1, 1.0 - prog * prog)))
            let sx = CGFloat(c.x * xScale)
            let sy = CGFloat(runwayCenterY - (c.y - 90.0) * altScale)
            let sz: CGFloat = (c.text.contains("LIFE") ? 28 : 22) * trScale
            drawText(ctx, c.text, sx + 2, sy + 2, size: sz, color: 0x000000, alpha: alpha)
            drawText(ctx, c.text, sx, sy, size: sz, color: c.color, alpha: alpha)
        }

        ctx.restoreGState() // shake

        if coverMode {
            // Animated itch.io cover header
            drawText(ctx, "DOGFIGHT ARENA", width * 0.5, height * 0.13, size: 52, color: 0x3dff0d, weight: .black, shadow: true)
            drawText(ctx, "1–4 PLAYER BIPLANE COMBAT", width * 0.5, height * 0.21, size: 19, color: 0xffe04c, shadow: true)
            ctx.restoreGState()
            return
        }

        // Footer bar
        let footCol: UInt32 = snap.map == .carrier ? 0x3d454f : (snap.map == .canyon ? 0xad703d : snap.theme.groundColor)
        ctx.setFillColor(cg(footCol))
        ctx.fill(CGRect(x: 0, y: arenaH, width: width, height: footerH))

        let fracs: [CGFloat] = [0.095, 0.381, 0.619, 0.905]
        for i in 0..<min(4, snap.planes.count) {
            let p = snap.planes[i]
            let cx = width * fracs[i]
            let cy = arenaH + footerH * 0.44
            drawText(ctx, "\(p.lives)", cx, cy, size: footerH * 0.56, color: 0xffffff)
            ctx.setFillColor(cg(playerPrimary[i]))
            ctx.fill(CGRect(x: cx - 42 * trScale, y: arenaH + footerH - 22 * trScale, width: 84 * trScale, height: 5 * trScale))
            if snap.balloonsEnabled {
                for k in 0..<5 {
                    let dotX = cx - 22 * trScale + CGFloat(k) * 11 * trScale
                    let dotY = arenaH + footerH - 10 * trScale
                    let r: CGFloat = 3.5 * trScale
                    ctx.setFillColor(cg(k < p.balloonPoints ? 0xffff00 : 0x000000, k < p.balloonPoints ? 1.0 : 0.36))
                    ctx.fillEllipse(in: CGRect(x: dotX - r, y: dotY - r, width: r * 2, height: r * 2))
                }
            } else {
                let tag = snap.teamPlay ? "T\((i % 2) + 1)·\(snap.botTags[i])" : snap.botTags[i]
                if !tag.isEmpty {
                    drawText(ctx, tag, cx, arenaH + footerH - 9 * trScale, size: 13 * trScale, color: 0xffffff, alpha: 0.9)
                }
            }
        }

        // Dynamic Wind pill
        if snap.windEnabled {
            let aw = abs(snap.windNorm)
            let label: String
            if aw < 0.14 { label = "CALM" }
            else {
                let n = aw > 0.68 ? 3 : (aw > 0.36 ? 2 : 1)
                let g = snap.windNorm < 0 ? "◀" : "▶"
                label = "WIND " + String(repeating: g, count: n)
            }
            let pw = CGFloat(label.count) * 13 * trScale + 34 * trScale
            let px = width - 22 * trScale - pw
            rr(ctx, px, 18 * trScale, pw, 36 * trScale, 9 * trScale)
            ctx.setFillColor(cg(0x000000, 0.62)); ctx.fillPath()
            drawText(ctx, label, px + pw * 0.5, 36 * trScale, size: 18 * trScale, color: 0xffffff)
        }

        // Scene cinematic overlays
        if snap.sceneIndex == 0 {
            drawTitleSlam(ctx, width, height, snap.sceneTime)
        } else if snap.sceneIndex == 5 {
            drawEndCard(ctx, width, height, snap.sceneTime)
        } else if !snap.titleHeadline.isEmpty {
            drawLowerThird(ctx, width, arenaH, snap.titleHeadline, snap.titleSub, snap.sceneTime, snap.sceneDuration)
        }

        if snap.fadeAlpha > 0.005 {
            ctx.setFillColor(cg(0x000000, CGFloat(min(1.0, snap.fadeAlpha))))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }

        ctx.restoreGState()
    }

    private static func drawTitleSlam(_ ctx: CGContext, _ w: CGFloat, _ h: CGFloat, _ t: Double) {
        guard t > 0.85 else { return }
        let p = min(1.0, (t - 0.85) / 0.45)
        let ease = 1.0 - pow(1.0 - p, 3.0)
        let scale = CGFloat(1.35 - 0.35 * ease)
        let alpha = CGFloat(min(1.0, p * 1.4))

        ctx.saveGState()
        ctx.translateBy(x: w * 0.5, y: h * 0.37)
        ctx.scaleBy(x: scale, y: scale)
        drawText(ctx, "DOGFIGHT ARENA", 0, -24, size: h * 0.115, color: 0x3dff0d, alpha: alpha, weight: .black, shadow: true)
        drawText(ctx, "1–4 PLAYER CLASSIC BIPLANE COMBAT", 0, h * 0.075, size: h * 0.036, color: 0xffe04c, alpha: alpha, shadow: true)
        ctx.restoreGState()
    }

    private static func drawLowerThird(_ ctx: CGContext, _ w: CGFloat, _ arenaH: CGFloat,
                                       _ head: String, _ sub: String, _ t: Double, _ dur: Double) {
        let fadeIn = min(1.0, max(0.0, (t - 0.35) / 0.35))
        let fadeOut = min(1.0, max(0.0, (dur - 0.45 - t) / 0.4))
        let a = CGFloat(min(fadeIn, fadeOut))
        guard a > 0.02 else { return }

        let s = w / 1920.0
        let boxH: CGFloat = 104 * s
        let boxW: CGFloat = max(CGFloat(head.count) * 23 * s, CGFloat(sub.count) * 14 * s) + 74 * s
        let bx: CGFloat = 64 * s - (1.0 - a) * 28 * s
        let by: CGFloat = arenaH - boxH - 42 * s

        rr(ctx, bx, by, boxW, boxH, 12 * s)
        ctx.setFillColor(cg(0x050914, 0.80 * a)); ctx.fillPath()
        ctx.setFillColor(cg(0x3dff0d, a))
        ctx.fill(CGRect(x: bx, y: by + 10 * s, width: 7 * s, height: boxH - 20 * s))

        drawText(ctx, head, bx + 28 * s, by + 35 * s, size: 34 * s, color: 0xffffff, alpha: a, align: -1, weight: .black)
        drawText(ctx, sub, bx + 28 * s, by + 72 * s, size: 21 * s, color: 0xffe04c, alpha: a, align: -1)
    }

    private static func drawEndCard(_ ctx: CGContext, _ w: CGFloat, _ h: CGFloat, _ t: Double) {
        let a = CGFloat(min(1.0, t / 0.5))
        let s = w / 1920.0
        ctx.setFillColor(cg(0x050914, 0.72 * a))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        drawText(ctx, "DOGFIGHT ARENA", w * 0.5, h * 0.28, size: 108 * s, color: 0x3dff0d, alpha: a, weight: .black, shadow: true)
        drawText(ctx, "WEB  ·  MACOS  ·  GOOGLE TV", w * 0.5, h * 0.40, size: 32 * s, color: 0xffffff, alpha: a)

        let btnW: CGFloat = 460 * s
        let btnH: CGFloat = 86 * s
        let pulse = CGFloat(1.0 + sin(t * 5.0) * 0.025)
        ctx.saveGState()
        ctx.translateBy(x: w * 0.5, y: h * 0.55)
        ctx.scaleBy(x: pulse, y: pulse)
        rr(ctx, -btnW * 0.5, -btnH * 0.5, btnW, btnH, 18 * s)
        ctx.setFillColor(cg(0x3dff0d, a)); ctx.fillPath()
        drawText(ctx, "PLAY FREE NOW", 0, 2 * s, size: 42 * s, color: 0x061403, alpha: a, weight: .black)
        ctx.restoreGState()

        drawText(ctx, "rvandlik.itch.io/dogfight-arena", w * 0.5, h * 0.69, size: 34 * s, color: 0xffe04c, alpha: a)
        drawText(ctx, "merlin21-hub.github.io/Dogfight", w * 0.5, h * 0.75, size: 28 * s, color: 0x8ff5ff, alpha: a)
        drawText(ctx, "Clean-room remake inspired by Dan Rhodes · 1994", w * 0.5, h * 0.85, size: 20 * s, color: 0xffffff, alpha: 0.68 * a)
    }

    private static func drawTerrainAndObstacles(_ ctx: CGContext, _ w: CGFloat, _ h: CGFloat,
                                                _ arenaH: CGFloat, _ groundY: CGFloat, _ snap: FrameSnapshot) {
        switch snap.map {
        case .canyon:
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0, y: groundY))
            let maxH = arenaH * (64.0 / 256.0)
            for x in stride(from: 0, through: Int(w) + 24, by: 24) {
                let n = Double(x) / Double(w)
                let ry = maxH * CGFloat(0.48 + sin(n * .pi * 4 + 0.4) * 0.24 + cos(n * .pi * 9) * 0.14)
                ctx.addLine(to: CGPoint(x: CGFloat(x), y: groundY - ry))
            }
            ctx.addLine(to: CGPoint(x: w, y: groundY))
            ctx.closePath()
            ctx.setFillColor(cg(0x5c3024, 0.85)); ctx.fillPath()
            ctx.setFillColor(cg(0xad703d)); ctx.fill(CGRect(x: 0, y: groundY, width: w, height: h - groundY))
            ctx.setFillColor(cg(0xdba35c)); ctx.fill(CGRect(x: 0, y: groundY, width: w, height: 3))

            let specs: [(CGFloat, CGFloat)] = [(0 / 336, 12 / 336), (156 / 336, 180 / 336), (324 / 336, 336 / 336)]
            let hm = arenaH * (22.0 / 238.0)
            for (i, sp) in specs.enumerated() {
                let x = w * sp.0
                let mw = w * (sp.1 - sp.0)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: x - 3, y: groundY))
                ctx.addLine(to: CGPoint(x: x + 1, y: groundY - hm))
                ctx.addLine(to: CGPoint(x: x + mw * 0.28, y: groundY - hm - 6))
                ctx.addLine(to: CGPoint(x: x + mw * 0.72, y: groundY - hm - 6))
                ctx.addLine(to: CGPoint(x: x + mw - 1, y: groundY - hm))
                ctx.addLine(to: CGPoint(x: x + mw + 3, y: groundY))
                ctx.closePath()
                ctx.setFillColor(cg(0x9e542e)); ctx.fillPath()
                ctx.setFillColor(cg(0x66331f, 0.68)); ctx.fill(CGRect(x: x + 2, y: groundY - hm * 0.34, width: mw - 4, height: 5))
                ctx.setFillColor(cg(0xcc804a, 0.70)); ctx.fill(CGRect(x: x + 2, y: groundY - hm * 0.68, width: mw - 4, height: 5))
                if i == 1 { drawWindsock(ctx, x + mw * 0.5, groundY - hm - 6, snap.windNorm, snap.socksPhase, w / 1280) }
            }

        case .carrier:
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0, y: h))
            let waveBase = groundY - 14 * (h / 720)
            for x in stride(from: 0, through: Int(w) + 18, by: 18) {
                let wy = waveBase + CGFloat(sin(Double(x) * 0.025 + snap.pulsePhase * 1.8) * 4.5)
                ctx.addLine(to: CGPoint(x: CGFloat(x), y: wy))
            }
            ctx.addLine(to: CGPoint(x: w, y: h))
            ctx.closePath()
            ctx.setFillColor(cg(0x0d427a)); ctx.fillPath()

            let ix = w * (150.0 / 336.0)
            let iw = w * (36.0 / 336.0)
            let ih = arenaH * (38.0 / 238.0)
            ctx.setFillColor(cg(0x4d617a, 0.72)); ctx.fill(CGRect(x: ix, y: groundY - ih, width: iw, height: ih))
            ctx.setStrokeColor(cg(0x29384d, 0.8)); ctx.setLineWidth(2)
            ctx.stroke(CGRect(x: ix, y: groundY - ih, width: iw, height: ih))
            let brTop = groundY - ih * 0.72
            ctx.setFillColor(cg(0x7a8fa8, 0.76)); ctx.fill(CGRect(x: ix - 12, y: brTop, width: iw + 24, height: 18))
            ctx.stroke(CGRect(x: ix - 12, y: brTop, width: iw + 24, height: 18))
            ctx.setFillColor(cg(snap.theme.litHangars ? 0xffe05c : 0x388ac7, 0.9))
            for j in 0..<5 {
                let wx = ix - 6 + CGFloat(j) * ((iw + 12 - 14) / 4)
                ctx.fill(CGRect(x: wx, y: brTop + 5, width: 8, height: 7))
            }
            let mastX = ix + iw * 0.5
            let mastTop = groundY - ih - 28 * (h / 720)
            ctx.setStrokeColor(cg(0x29384d, 0.85)); ctx.setLineWidth(2.5)
            ctx.move(to: CGPoint(x: mastX, y: groundY - ih)); ctx.addLine(to: CGPoint(x: mastX, y: mastTop)); ctx.strokePath()
            let sweep = CGFloat(abs(cos(snap.pulsePhase * 2.4)) * 30 + 6)
            ctx.setFillColor(cg(0xffffff, 0.7))
            ctx.fill(CGRect(x: mastX - sweep * 0.5, y: mastTop - 3, width: sweep, height: 5))
            drawWindsock(ctx, ix + iw * 0.2, groundY - ih, snap.windNorm, snap.socksPhase, w / 1280)

            ctx.setFillColor(cg(0x3d454f)); ctx.fill(CGRect(x: 0, y: groundY, width: w, height: h - groundY))
            ctx.setFillColor(cg(0xe0b82e)); ctx.fill(CGRect(x: 0, y: groundY, width: w, height: 4))
            ctx.setFillColor(cg(0xffffff, 0.65))
            var dx: CGFloat = 24
            while dx < w - 24 {
                ctx.fill(CGRect(x: dx, y: groundY + 7, width: 32, height: 4))
                dx += 66
            }

        case .airfield:
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0, y: groundY))
            let maxH = arenaH * (48.0 / 256.0)
            for x in stride(from: 0, through: Int(w) + 20, by: 20) {
                let n = Double(x) / Double(w)
                let ry = maxH * CGFloat(0.6 + sin(n * .pi * 5) * 0.25 + sin(n * .pi * 11) * 0.12)
                ctx.addLine(to: CGPoint(x: CGFloat(x), y: groundY - ry))
            }
            ctx.addLine(to: CGPoint(x: w, y: groundY))
            ctx.closePath()
            ctx.setFillColor(cg(snap.theme.hillColor)); ctx.fillPath()
            ctx.setFillColor(cg(snap.theme.groundColor)); ctx.fill(CGRect(x: 0, y: groundY, width: w, height: h - groundY))
            ctx.setFillColor(cg(snap.theme.groundEdgeColor)); ctx.fill(CGRect(x: 0, y: groundY, width: w, height: 4))

            let specs: [(CGFloat, CGFloat)] = [(0 / 336, 16 / 336), (152 / 336, 184 / 336), (320 / 336, 336 / 336)]
            let hh = arenaH * (16.0 / 256.0)
            let wallCol: UInt32 = snap.theme.id == "NIGHT_PATROL" ? 0x616b80
                : (snap.theme.id == "SUNSET_ACE" ? 0xdbb89e
                : (snap.theme.id == "STORM_FRONT" ? 0x9ea8b3 : 0xe6e3cf))
            let roofCol: UInt32 = snap.theme.id == "NIGHT_PATROL" ? 0x472414 : 0x8a3317
            let doorCol: UInt32 = snap.theme.id == "NIGHT_PATROL" ? 0xffc747
                : (snap.theme.id == "SUNSET_ACE" ? 0xeb943d : 0x471f0d)

            for (i, sp) in specs.enumerated() {
                let x = w * sp.0
                let hw = w * (sp.1 - sp.0)
                let wt = groundY - hh
                let peak = wt - hh * 0.36
                ctx.setFillColor(cg(0x737570)); ctx.fill(CGRect(x: x - 1, y: groundY - 5, width: hw + 2, height: 5))
                ctx.setFillColor(cg(wallCol)); ctx.fill(CGRect(x: x, y: wt, width: hw, height: groundY - 5 - wt))
                ctx.beginPath()
                ctx.move(to: CGPoint(x: x, y: wt + 1))
                ctx.addLine(to: CGPoint(x: x + hw * 0.5, y: peak + 2))
                ctx.addLine(to: CGPoint(x: x + hw, y: wt + 1))
                ctx.closePath(); ctx.setFillColor(cg(wallCol)); ctx.fillPath()
                ctx.beginPath()
                ctx.move(to: CGPoint(x: x - 6, y: wt + 2))
                ctx.addLine(to: CGPoint(x: x + hw * 0.5, y: peak))
                ctx.addLine(to: CGPoint(x: x + hw + 6, y: wt + 2))
                ctx.closePath(); ctx.setFillColor(cg(roofCol)); ctx.fillPath()

                let dw = hw * 0.44
                let dh = hh * 0.60
                let dx = x + (hw - dw) * 0.5
                let dy = groundY - dh
                ctx.setFillColor(cg(doorCol)); ctx.fill(CGRect(x: dx, y: dy, width: dw, height: dh))
                ctx.setStrokeColor(cg(0x382414)); ctx.setLineWidth(1.6)
                ctx.stroke(CGRect(x: dx, y: dy, width: dw, height: dh))
                if i == 1 {
                    ctx.setFillColor(cg(snap.theme.litHangars ? 0xffd961 : 0x5c94c7, 0.85))
                    for wx in [x + hw * 0.1, x + hw * 0.8] {
                        ctx.fill(CGRect(x: wx, y: wt + hh * 0.28, width: hw * 0.1, height: hh * 0.22))
                    }
                    drawWindsock(ctx, x + hw * 0.5, peak, snap.windNorm, snap.socksPhase, w / 1280)
                }
            }
        }
    }

    private static func drawWindsock(_ ctx: CGContext, _ poleX: CGFloat, _ baseY: CGFloat, _ windNorm: Double, _ phase: Double, _ sc: CGFloat) {
        let absW = CGFloat(abs(windNorm))
        let topY = baseY - 24 * sc
        ctx.setStrokeColor(cg(0xffffff, 0.9)); ctx.setLineWidth(2 * sc)
        ctx.move(to: CGPoint(x: poleX, y: baseY + 1)); ctx.addLine(to: CGPoint(x: poleX, y: topY)); ctx.strokePath()
        let dir: CGFloat = windNorm >= 0 ? 1 : -1
        let flutter = CGFloat(sin(phase) * (1.5 + abs(windNorm) * 3.8)) * sc
        let len = (11 + absW * 22) * sc
        let droop = 13 * sc * (1 - min(1, absW * 1.15))
        for s in 0..<4 {
            let t0 = CGFloat(s) / 4.0, t1 = CGFloat(s + 1) / 4.0
            let h0 = (6.0 - t0 * 2.8) * sc, h1 = (6.0 - t1 * 2.8) * sc
            ctx.beginPath()
            ctx.move(to: CGPoint(x: poleX + dir * len * t0, y: topY + (droop + flutter) * t0))
            ctx.addLine(to: CGPoint(x: poleX + dir * len * t1, y: topY + (droop + flutter) * t1))
            ctx.addLine(to: CGPoint(x: poleX + dir * len * t1, y: topY + (droop + flutter) * t1 + h1))
            ctx.addLine(to: CGPoint(x: poleX + dir * len * t0, y: topY + (droop + flutter) * t0 + h0))
            ctx.closePath(); ctx.setFillColor(cg(s % 2 == 0 ? 0xff571f : 0xffffff)); ctx.fillPath()
        }
    }

    private static func drawPlane(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ angle: Double,
                                  _ playerID: Int, _ scale: CGFloat, _ eng: Bool, _ teamPlay: Bool, _ phase: Double) {
        let idx = abs(playerID) % 4
        let facesRight = cos(angle) >= 0
        let upright = facesRight ? angle : (angle >= 0 ? angle - .pi : angle + .pi)
        let teamCol: UInt32 = (playerID % 2 == 0) ? 0x8ff5ff : 0xff523d

        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.rotate(by: CGFloat(-upright))
        ctx.scaleBy(x: facesRight ? scale : -scale, y: scale)

        ctx.setStrokeColor(cg(0x12141a)); ctx.setLineWidth(2.1)
        ctx.move(to: CGPoint(x: 11, y: 5)); ctx.addLine(to: CGPoint(x: 9, y: 15)); ctx.strokePath()
        ctx.move(to: CGPoint(x: 3, y: 5.5)); ctx.addLine(to: CGPoint(x: 9, y: 15)); ctx.strokePath()
        ctx.setStrokeColor(cg(0x754d29)); ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: 11, y: 5)); ctx.addLine(to: CGPoint(x: 9, y: 15)); ctx.strokePath()
        ctx.move(to: CGPoint(x: 3, y: 5.5)); ctx.addLine(to: CGPoint(x: 9, y: 15)); ctx.strokePath()
        ctx.setFillColor(cg(0x1f2126)); ctx.fillEllipse(in: CGRect(x: 4.5, y: 10.5, width: 9, height: 9))
        ctx.setStrokeColor(cg(0x12141a)); ctx.setLineWidth(1.2); ctx.strokeEllipse(in: CGRect(x: 4.5, y: 10.5, width: 9, height: 9))
        ctx.setFillColor(cg(playerStripe[idx])); ctx.fillEllipse(in: CGRect(x: 7, y: 13, width: 4, height: 4))

        ctx.setStrokeColor(cg(0x12141a)); ctx.setLineWidth(1.6)
        ctx.move(to: CGPoint(x: -22, y: 3)); ctx.addLine(to: CGPoint(x: -26, y: 8)); ctx.strokePath()

        ctx.beginPath()
        ctx.move(to: CGPoint(x: -20, y: -1)); ctx.addLine(to: CGPoint(x: -25.5, y: -11.5))
        ctx.addQuadCurve(to: CGPoint(x: -31, y: -6), control: CGPoint(x: -30, y: -12))
        ctx.addQuadCurve(to: CGPoint(x: -28.5, y: 1.5), control: CGPoint(x: -31.5, y: 0))
        ctx.closePath(); ctx.setFillColor(cg(playerPrimary[idx])); ctx.fillPath()
        ctx.setFillColor(cg(teamPlay ? teamCol : playerStripe[idx])); ctx.fill(CGRect(x: -30, y: -7.5, width: 6, height: 3.5))
        ctx.setStrokeColor(cg(0x12141a)); ctx.setLineWidth(1.3)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: -20, y: -1)); ctx.addLine(to: CGPoint(x: -25.5, y: -11.5))
        ctx.addQuadCurve(to: CGPoint(x: -31, y: -6), control: CGPoint(x: -30, y: -12))
        ctx.addQuadCurve(to: CGPoint(x: -28.5, y: 1.5), control: CGPoint(x: -31.5, y: 0))
        ctx.closePath(); ctx.strokePath()

        rr(ctx, -29, -2, 10.5, 3.6, 1.8); ctx.setFillColor(cg(playerShadow[idx])); ctx.fillPath()
        rr(ctx, -29, -2, 10.5, 3.6, 1.8); ctx.setStrokeColor(cg(0x12141a)); ctx.setLineWidth(1.1); ctx.strokePath()
        rr(ctx, -6.5, 4, 20.5, 4.2, 2); ctx.setFillColor(cg(playerShadow[idx])); ctx.fillPath()
        rr(ctx, -6.5, 4, 20.5, 4.2, 2); ctx.setStrokeColor(cg(0x12141a)); ctx.setLineWidth(1.3); ctx.strokePath()

        func fuse() {
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 24, y: -4.8)); ctx.addLine(to: CGPoint(x: 15, y: -6.4))
            ctx.addLine(to: CGPoint(x: 4, y: -5.6)); ctx.addLine(to: CGPoint(x: -26, y: -1.8))
            ctx.addLine(to: CGPoint(x: -26, y: 2.8)); ctx.addLine(to: CGPoint(x: 6, y: 6.2))
            ctx.addLine(to: CGPoint(x: 22.5, y: 5.2))
            ctx.addQuadCurve(to: CGPoint(x: 24, y: -4.8), control: CGPoint(x: 26.5, y: 0.2))
            ctx.closePath()
        }
        fuse(); ctx.setFillColor(cg(playerPrimary[idx])); ctx.fillPath()
        ctx.setStrokeColor(cg(playerHighlight[idx])); ctx.setLineWidth(1.6)
        ctx.move(to: CGPoint(x: 14, y: -5.4)); ctx.addLine(to: CGPoint(x: -24, y: -1.3)); ctx.strokePath()
        ctx.setFillColor(cg(teamPlay ? teamCol : playerStripe[idx])); rr(ctx, -17, -1.2, 13, 3.4, 1); ctx.fillPath()

        ctx.beginPath()
        ctx.move(to: CGPoint(x: 16.5, y: -6.2)); ctx.addLine(to: CGPoint(x: 24, y: -4.8))
        ctx.addQuadCurve(to: CGPoint(x: 22.5, y: 5.2), control: CGPoint(x: 26.5, y: 0.2))
        ctx.addLine(to: CGPoint(x: 16.5, y: 5.6)); ctx.closePath()
        ctx.setFillColor(cg(0xb8c2d1)); ctx.fillPath()
        fuse(); ctx.setStrokeColor(cg(0x12141a)); ctx.setLineWidth(1.4); ctx.strokePath()

        ctx.setFillColor(cg(0x292b33)); ctx.fill(CGRect(x: 13, y: -7.6, width: 11.5, height: 1.8))
        rr(ctx, -7.5, -6.8, 8.5, 3.8, 1.5); ctx.setFillColor(cg(0x241c17)); ctx.fillPath()
        ctx.setStrokeColor(cg(0xffffff, 0.85)); ctx.setLineWidth(1.3)
        ctx.move(to: CGPoint(x: 1, y: -5.4)); ctx.addLine(to: CGPoint(x: -1.4, y: -9)); ctx.strokePath()
        ctx.setFillColor(cg(0x754d29)); ctx.fillEllipse(in: CGRect(x: -5.6, y: -9.4, width: 5, height: 5))
        ctx.setFillColor(cg(0xe0f5ff)); ctx.fill(CGRect(x: -2.2, y: -7.6, width: 1.8, height: 1.3))

        for sx in [-1.5, 10.5] as [CGFloat] {
            ctx.setStrokeColor(cg(0x12141a)); ctx.setLineWidth(2.2)
            ctx.move(to: CGPoint(x: sx, y: -11)); ctx.addLine(to: CGPoint(x: sx - 1.2, y: 4.5)); ctx.strokePath()
            ctx.setStrokeColor(cg(0x754d29)); ctx.setLineWidth(1.1)
            ctx.move(to: CGPoint(x: sx, y: -11)); ctx.addLine(to: CGPoint(x: sx - 1.2, y: 4.5)); ctx.strokePath()
        }
        rr(ctx, -4.5, -14.8, 22.5, 4.6, 2.2); ctx.setFillColor(cg(playerPrimary[idx])); ctx.fillPath()
        rr(ctx, -3.2, -14.2, 19.5, 1.5, 0.8); ctx.setFillColor(cg(playerHighlight[idx])); ctx.fillPath()
        if teamPlay { ctx.setFillColor(cg(teamCol)); ctx.fill(CGRect(x: 10.5, y: -14.4, width: 4.5, height: 3.8)) }
        rr(ctx, -4.5, -14.8, 22.5, 4.6, 2.2); ctx.setStrokeColor(cg(0x12141a)); ctx.setLineWidth(1.35); ctx.strokePath()

        ctx.beginPath()
        ctx.move(to: CGPoint(x: 24, y: -3.2)); ctx.addLine(to: CGPoint(x: 29, y: 0)); ctx.addLine(to: CGPoint(x: 24, y: 3.2))
        ctx.closePath(); ctx.setFillColor(cg(playerHighlight[idx])); ctx.fillPath()

        if eng {
            let dh = CGFloat(22.0 * (0.76 + abs(sin(phase * 42.0 + Double(playerID))) * 0.24))
            ctx.setFillColor(cg(0xffffff, 0.62))
            ctx.fillEllipse(in: CGRect(x: 25.4, y: -dh * 0.5, width: 3.2, height: dh))
        } else {
            rr(ctx, 25.8, -10.5, 2.4, 21, 1); ctx.setFillColor(cg(0x241f1a)); ctx.fillPath()
        }
        ctx.restoreGState()
    }

    private static func drawBalloon(_ ctx: CGContext, _ b: BalloonSnapshot, _ x: CGFloat, _ y: CGFloat, _ scale: CGFloat, _ phase: Double) {
        let dir: CGFloat = b.vx >= 0 ? 1 : -1
        let sway = CGFloat(sin(phase * 2.2 + Double(b.id)) * 0.04)
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.rotate(by: sway)
        ctx.scaleBy(x: scale * dir, y: scale)

        if b.isZeppelin {
            ctx.setFillColor(cg(0xbdc7d6)); ctx.fillEllipse(in: CGRect(x: -54, y: -19, width: 108, height: 38))
            ctx.setFillColor(cg(0xebf2fa, 0.65)); ctx.fillEllipse(in: CGRect(x: -46, y: -15, width: 92, height: 14))
            ctx.setFillColor(cg(0x6b758a, 0.6)); ctx.fillEllipse(in: CGRect(x: -46, y: 5, width: 92, height: 11))
            ctx.setStrokeColor(cg(0x14171f, 0.35)); ctx.setLineWidth(1.1)
            for rx in [-28, -10, 8, 26] as [CGFloat] {
                ctx.move(to: CGPoint(x: rx, y: -17))
                ctx.addQuadCurve(to: CGPoint(x: rx, y: 17), control: CGPoint(x: rx + 4, y: 0))
                ctx.strokePath()
            }
            ctx.setFillColor(cg(0xd6382e, 0.9)); ctx.fill(CGRect(x: 24, y: -14, width: 9, height: 28))
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -36, y: -14)); ctx.addLine(to: CGPoint(x: -54, y: -27)); ctx.addLine(to: CGPoint(x: -52, y: -8))
            ctx.closePath(); ctx.setFillColor(cg(0x949eb3)); ctx.fillPath()
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -36, y: 14)); ctx.addLine(to: CGPoint(x: -54, y: 26)); ctx.addLine(to: CGPoint(x: -52, y: 8))
            ctx.closePath(); ctx.setFillColor(cg(0x808a9e)); ctx.fillPath()
            ctx.setStrokeColor(cg(0x14171f)); ctx.setLineWidth(1.6)
            ctx.strokeEllipse(in: CGRect(x: -54, y: -19, width: 108, height: 38))
            rr(ctx, -14, 19, 28, 9, 3); ctx.setFillColor(cg(0x474d5c)); ctx.fillPath()
            ctx.setFillColor(cg(0xffe073))
            ctx.fill(CGRect(x: -8, y: 22, width: 3.5, height: 3))
            ctx.fill(CGRect(x: -1, y: 22, width: 3.5, height: 3))
            ctx.fill(CGRect(x: 6, y: 22, width: 3.5, height: 3))
            if b.hp < b.maxHP {
                let tw = CGFloat(b.maxHP) * 10 - 3
                let sx = -tw * 0.5
                for i in 0..<b.maxHP {
                    ctx.setFillColor(cg(i < b.hp ? 0xfad129 : 0x000000, i < b.hp ? 1.0 : 0.45))
                    ctx.fill(CGRect(x: sx + CGFloat(i) * 10, y: 33, width: 7, height: 4))
                }
            }
        } else {
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: -26, y: -16, width: 52, height: 32))
            ctx.clip()
            ctx.setFillColor(cg(0xe03d2e)); ctx.fill(CGRect(x: -26, y: -16, width: 52, height: 32))
            ctx.setFillColor(cg(0xfaebc2)); ctx.fill(CGRect(x: -8, y: -16, width: 16, height: 32))
            ctx.setFillColor(cg(0xffffff, 0.32)); ctx.fillEllipse(in: CGRect(x: -18, y: -12, width: 36, height: 9))
            ctx.restoreGState()
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -18, y: -12)); ctx.addLine(to: CGPoint(x: -31, y: -21)); ctx.addLine(to: CGPoint(x: -28, y: -6))
            ctx.closePath(); ctx.setFillColor(cg(0xb82e24)); ctx.fillPath()
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -18, y: 12)); ctx.addLine(to: CGPoint(x: -31, y: 20)); ctx.addLine(to: CGPoint(x: -28, y: 6))
            ctx.closePath(); ctx.setFillColor(cg(0xb82e24)); ctx.fillPath()
            ctx.setStrokeColor(cg(0x14171f)); ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: CGRect(x: -26, y: -16, width: 52, height: 32))
            ctx.setLineWidth(1.0)
            ctx.move(to: CGPoint(x: -7, y: 14)); ctx.addLine(to: CGPoint(x: -4, y: 25)); ctx.strokePath()
            ctx.move(to: CGPoint(x: 7, y: 14)); ctx.addLine(to: CGPoint(x: 4, y: 25)); ctx.strokePath()
            rr(ctx, -6, 24, 12, 8, 1.5); ctx.setFillColor(cg(0x996633)); ctx.fillPath()
            rr(ctx, -6, 24, 12, 8, 1.5); ctx.setStrokeColor(cg(0x14171f)); ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private static func drawExplosion(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ counter: Int, _ heading: Int, _ pCol: UInt32, _ sc: CGFloat) {
        let pal: [UInt32] = [0xffee00, 0xff1100, 0x000000]
        let idx = ((heading >> 3) + max(0, counter)) % pal.lengthSafe
        let prim = pal[idx]
        let sec = pal[(idx + 1) % pal.count]
        let phase = CGFloat(max(0, min(4, counter))) / 4.0
        let r = (20 + (1 - phase) * 34) * sc
        ctx.setFillColor(cg(sec, 0.72)); ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(cg(pCol, 0.88)); ctx.setLineWidth(2.6 * sc)
        ctx.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        let r2 = max(6 * sc, r * 0.45)
        ctx.setFillColor(cg(prim, 0.94)); ctx.fillEllipse(in: CGRect(x: x - r2, y: y - r2, width: r2 * 2, height: r2 * 2))
    }

    private static func drawCloud(_ ctx: CGContext, _ cx: CGFloat, _ cy: CGFloat, _ cw: CGFloat, _ ch: CGFloat, _ hex: UInt32) {
        ctx.setFillColor(cg(hex, 0.96))
        let blobs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0, 0, cw * 0.52, ch * 0.5),
            (-cw * 0.28, ch * 0.18, cw * 0.44, ch * 0.4),
            (cw * 0.27, ch * 0.12, cw * 0.46, ch * 0.41),
        ]
        for b in blobs {
            ctx.fillEllipse(in: CGRect(x: cx + b.0 - b.2, y: cy + b.1 - b.3, width: b.2 * 2, height: b.3 * 2))
        }
    }
}

private extension Array {
    var lengthSafe: Int { count }
}
