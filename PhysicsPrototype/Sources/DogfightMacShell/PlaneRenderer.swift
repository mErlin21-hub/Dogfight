import SwiftUI
import DogfightPhysics

/// Crisp, resolution-independent WWI biplane renderer drawn directly via SwiftUI `GraphicsContext`.
/// Local coordinates are centered at (0, 0), facing **+X** (nose right, upper wing at -Y, wheels at +Y).
enum VectorPlaneRenderer {
    private struct Livery {
        let primary: Color
        let highlight: Color
        let shadow: Color
        let stripe: Color
    }

    private static let liveries: [Livery] = [
        // 0: Blue
        Livery(
            primary: Color(red: 0.16, green: 0.48, blue: 0.98),
            highlight: Color(red: 0.48, green: 0.74, blue: 1.00),
            shadow: Color(red: 0.08, green: 0.24, blue: 0.62),
            stripe: Color(red: 0.94, green: 0.96, blue: 1.00)
        ),
        // 1: Orange
        Livery(
            primary: Color(red: 1.00, green: 0.56, blue: 0.08),
            highlight: Color(red: 1.00, green: 0.80, blue: 0.36),
            shadow: Color(red: 0.66, green: 0.28, blue: 0.04),
            stripe: Color(red: 1.00, green: 0.96, blue: 0.82)
        ),
        // 2: Green
        Livery(
            primary: Color(red: 0.18, green: 0.80, blue: 0.24),
            highlight: Color(red: 0.52, green: 0.96, blue: 0.52),
            shadow: Color(red: 0.07, green: 0.44, blue: 0.11),
            stripe: Color(red: 0.94, green: 1.00, blue: 0.90)
        ),
        // 3: Purple
        Livery(
            primary: Color(red: 0.68, green: 0.30, blue: 0.96),
            highlight: Color(red: 0.86, green: 0.62, blue: 1.00),
            shadow: Color(red: 0.38, green: 0.12, blue: 0.60),
            stripe: Color(red: 0.98, green: 0.92, blue: 1.00)
        )
    ]

    static func draw(
        in context: GraphicsContext,
        at point: CGPoint,
        angle: Double,
        playerID: Int,
        size: CGSize,
        engineRunning: Bool,
        teamPlay: Bool,
        pulsePhase: Double
    ) {
        let livery = liveries[abs(playerID) % liveries.count]
        let outline = Color(red: 0.07, green: 0.08, blue: 0.10)
        let metal = Color(red: 0.72, green: 0.76, blue: 0.82)
        let wood = Color(red: 0.46, green: 0.30, blue: 0.16)
        let facesRight = cos(angle) >= 0
        let uprightAngle = facesRight ? angle : (angle >= 0 ? angle - .pi : angle + .pi)
        let scale = max(0.8, size.width / 64.0)

        var ctx = context
        ctx.concatenate(
            CGAffineTransform(translationX: point.x, y: point.y)
                .rotated(by: CGFloat(-uprightAngle))
                .scaledBy(x: facesRight ? scale : -scale, y: scale)
        )

        let teamColor: Color = CombatModel.teamID(for: playerID) == 0
            ? Color(red: 0.56, green: 0.96, blue: 1.00)
            : Color(red: 1.00, green: 0.32, blue: 0.24)

        // Undercarriage V-struts + wheel
        var gearFront = Path()
        gearFront.move(to: CGPoint(x: 11, y: 5))
        gearFront.addLine(to: CGPoint(x: 9, y: 15))
        var gearRear = Path()
        gearRear.move(to: CGPoint(x: 3, y: 5.5))
        gearRear.addLine(to: CGPoint(x: 9, y: 15))
        ctx.stroke(gearFront, with: .color(outline), lineWidth: 2.0)
        ctx.stroke(gearRear, with: .color(outline), lineWidth: 2.0)
        ctx.stroke(gearFront, with: .color(wood), lineWidth: 1.0)
        ctx.stroke(gearRear, with: .color(wood), lineWidth: 1.0)

        let tire = Path(ellipseIn: CGRect(x: 4.5, y: 10.5, width: 9.0, height: 9.0))
        ctx.fill(tire, with: .color(Color(red: 0.12, green: 0.13, blue: 0.15)))
        ctx.stroke(tire, with: .color(outline), lineWidth: 1.2)
        let hub = Path(ellipseIn: CGRect(x: 7.0, y: 13.0, width: 4.0, height: 4.0))
        ctx.fill(hub, with: .color(livery.stripe))

        // Tail skid
        var skid = Path()
        skid.move(to: CGPoint(x: -22, y: 3))
        skid.addLine(to: CGPoint(x: -26, y: 8))
        ctx.stroke(skid, with: .color(outline), lineWidth: 1.6)

        // Sculpted rudder / vertical stabilizer
        var rudder = Path()
        rudder.move(to: CGPoint(x: -20, y: -1))
        rudder.addLine(to: CGPoint(x: -25.5, y: -11.5))
        rudder.addQuadCurve(to: CGPoint(x: -31, y: -6), control: CGPoint(x: -30, y: -12))
        rudder.addQuadCurve(to: CGPoint(x: -28.5, y: 1.5), control: CGPoint(x: -31.5, y: 0))
        rudder.closeSubpath()
        ctx.fill(rudder, with: .color(livery.primary))
        if teamPlay {
            let band = Path(CGRect(x: -30, y: -7.5, width: 6, height: 3.5))
            ctx.fill(band, with: .color(teamColor))
        } else {
            let band = Path(CGRect(x: -29.5, y: -7.0, width: 5, height: 2.6))
            ctx.fill(band, with: .color(livery.stripe))
        }
        ctx.stroke(rudder, with: .color(outline), lineWidth: 1.3)

        // Horizontal tailplane / elevator
        let elevator = Path(roundedRect: CGRect(x: -29, y: -2.0, width: 10.5, height: 3.6), cornerRadius: 1.8)
        ctx.fill(elevator, with: .color(livery.shadow))
        ctx.stroke(elevator, with: .color(outline), lineWidth: 1.1)

        // Lower wing (sits slightly below fuselage)
        let lowerWing = Path(roundedRect: CGRect(x: -6.5, y: 4.0, width: 20.5, height: 4.2), cornerRadius: 2.0)
        ctx.fill(lowerWing, with: .color(livery.shadow))
        ctx.stroke(lowerWing, with: .color(outline), lineWidth: 1.3)

        // Tapered main fuselage
        var fuselage = Path()
        fuselage.move(to: CGPoint(x: 24, y: -4.8))
        fuselage.addLine(to: CGPoint(x: 15, y: -6.4))
        fuselage.addLine(to: CGPoint(x: 4, y: -5.6))
        fuselage.addLine(to: CGPoint(x: -26, y: -1.8))
        fuselage.addLine(to: CGPoint(x: -26, y: 2.8))
        fuselage.addLine(to: CGPoint(x: 6, y: 6.2))
        fuselage.addLine(to: CGPoint(x: 22.5, y: 5.2))
        fuselage.addQuadCurve(to: CGPoint(x: 24, y: -4.8), control: CGPoint(x: 26.5, y: 0.2))
        fuselage.closeSubpath()
        ctx.fill(fuselage, with: .color(livery.primary))

        // Fuselage top highlight & bottom shade strip
        var topSheen = Path()
        topSheen.move(to: CGPoint(x: 14, y: -5.4))
        topSheen.addLine(to: CGPoint(x: -24, y: -1.3))
        ctx.stroke(topSheen, with: .color(livery.highlight), lineWidth: 1.6)

        // Racing stripe / roundel on fuselage flank
        let flankStripe = Path(roundedRect: CGRect(x: -17, y: -1.2, width: 13, height: 3.4), cornerRadius: 1.0)
        ctx.fill(flankStripe, with: .color(teamPlay ? teamColor : livery.stripe))

        // Metallic radial engine cowling at nose
        var cowl = Path()
        cowl.move(to: CGPoint(x: 16.5, y: -6.2))
        cowl.addLine(to: CGPoint(x: 24, y: -4.8))
        cowl.addQuadCurve(to: CGPoint(x: 22.5, y: 5.2), control: CGPoint(x: 26.5, y: 0.2))
        cowl.addLine(to: CGPoint(x: 16.5, y: 5.6))
        cowl.closeSubpath()
        ctx.fill(cowl, with: .color(metal))
        ctx.stroke(cowl, with: .color(outline), lineWidth: 1.1)

        // Fuselage outer outline
        ctx.stroke(fuselage, with: .color(outline), lineWidth: 1.4)

        // Forward machine-gun barrel
        let gun = Path(CGRect(x: 13, y: -7.6, width: 11.5, height: 1.8))
        ctx.fill(gun, with: .color(Color(red: 0.16, green: 0.17, blue: 0.20)))

        // Open cockpit cutout, windscreen, and pilot helmet
        let cockpit = Path(roundedRect: CGRect(x: -7.5, y: -6.8, width: 8.5, height: 3.8), cornerRadius: 1.5)
        ctx.fill(cockpit, with: .color(Color(red: 0.14, green: 0.11, blue: 0.09)))
        var windscreen = Path()
        windscreen.move(to: CGPoint(x: 1.0, y: -5.4))
        windscreen.addLine(to: CGPoint(x: -1.4, y: -9.0))
        ctx.stroke(windscreen, with: .color(Color.white.opacity(0.85)), lineWidth: 1.3)

        let helmet = Path(ellipseIn: CGRect(x: -5.6, y: -9.4, width: 5.0, height: 5.0))
        ctx.fill(helmet, with: .color(wood))
        ctx.stroke(helmet, with: .color(outline), lineWidth: 1.0)
        let goggles = Path(CGRect(x: -2.2, y: -7.6, width: 1.8, height: 1.3))
        ctx.fill(goggles, with: .color(Color(red: 0.88, green: 0.96, blue: 1.00)))

        // Twin interplane wing struts
        for sx in [CGFloat(-1.5), CGFloat(10.5)] {
            var strut = Path()
            strut.move(to: CGPoint(x: sx, y: -11.0))
            strut.addLine(to: CGPoint(x: sx - 1.2, y: 4.5))
            ctx.stroke(strut, with: .color(outline), lineWidth: 2.2)
            ctx.stroke(strut, with: .color(wood), lineWidth: 1.1)
        }

        // Upper wing with highlight edge & wingtip stripe
        let upperWing = Path(roundedRect: CGRect(x: -4.5, y: -14.8, width: 22.5, height: 4.6), cornerRadius: 2.2)
        ctx.fill(upperWing, with: .color(livery.primary))
        let wingHighlight = Path(roundedRect: CGRect(x: -3.2, y: -14.2, width: 19.5, height: 1.5), cornerRadius: 0.8)
        ctx.fill(wingHighlight, with: .color(livery.highlight))
        if teamPlay {
            let tipBand = Path(CGRect(x: 10.5, y: -14.4, width: 4.5, height: 3.8))
            ctx.fill(tipBand, with: .color(teamColor))
        }
        ctx.stroke(upperWing, with: .color(outline), lineWidth: 1.35)

        // Nose spinner cone
        var spinner = Path()
        spinner.move(to: CGPoint(x: 24.0, y: -3.2))
        spinner.addLine(to: CGPoint(x: 29.0, y: 0.0))
        spinner.addLine(to: CGPoint(x: 24.0, y: 3.2))
        spinner.closeSubpath()
        ctx.fill(spinner, with: .color(livery.highlight))
        ctx.stroke(spinner, with: .color(outline), lineWidth: 1.1)

        // Propeller: spinning translucent disc when running, crisp twin blade when stopped/stalled.
        if engineRunning {
            let shimmer = CGFloat(0.76 + abs(sin(pulsePhase * 42.0 + Double(playerID))) * 0.24)
            let discH = 22.0 * shimmer
            let disc = Path(ellipseIn: CGRect(x: 25.4, y: -discH * 0.5, width: 3.2, height: discH))
            ctx.fill(disc, with: .color(Color.white.opacity(0.60)))
            ctx.stroke(disc, with: .color(Color.white.opacity(0.85)), lineWidth: 0.8)
        } else {
            let blade = Path(roundedRect: CGRect(x: 25.8, y: -10.5, width: 2.4, height: 21.0), cornerRadius: 1.0)
            ctx.fill(blade, with: .color(Color(red: 0.14, green: 0.12, blue: 0.10)))
            ctx.stroke(blade, with: .color(outline), lineWidth: 0.9)
        }
    }
}

/// Crisp vector renderer for WWI barrage balloons and armored Zeppelins.
enum VectorBalloonRenderer {
    static func draw(
        in context: GraphicsContext,
        balloon: CombatBalloon,
        at point: CGPoint,
        scale: CGFloat,
        pulsePhase: Double
    ) {
        let outline = Color(red: 0.08, green: 0.09, blue: 0.12)
        let dir: CGFloat = balloon.velocity.x >= 0 ? 1 : -1
        let sway = CGFloat(sin(pulsePhase * 2.2 + Double(balloon.id)) * 0.04)

        var ctx = context
        ctx.concatenate(
            CGAffineTransform(translationX: point.x, y: point.y)
                .rotated(by: sway)
                .scaledBy(x: scale * dir, y: scale)
        )

        if balloon.isZeppelin {
            // Rigid metallic Zeppelin airship
            let hullRect = CGRect(x: -54, y: -19, width: 108, height: 38)
            let hull = Path(ellipseIn: hullRect)
            ctx.fill(hull, with: .color(Color(red: 0.74, green: 0.78, blue: 0.84)))

            // Highlight top band & darker underside
            let sheen = Path(ellipseIn: CGRect(x: -46, y: -15, width: 92, height: 14))
            ctx.fill(sheen, with: .color(Color(red: 0.92, green: 0.95, blue: 0.98).opacity(0.65)))
            let shade = Path(ellipseIn: CGRect(x: -46, y: 5, width: 92, height: 11))
            ctx.fill(shade, with: .color(Color(red: 0.42, green: 0.46, blue: 0.54).opacity(0.6)))

            // Ribbed panel seams
            for rx in [CGFloat(-28), -10, 8, 26] {
                var rib = Path()
                rib.move(to: CGPoint(x: rx, y: -17))
                rib.addQuadCurve(to: CGPoint(x: rx, y: 17), control: CGPoint(x: rx + 4, y: 0))
                ctx.stroke(rib, with: .color(outline.opacity(0.35)), lineWidth: 1.1)
            }

            // Red armored nose stripe & tail fins
            let stripe = Path(CGRect(x: 24, y: -14, width: 9, height: 28))
            ctx.fill(stripe, with: .color(Color(red: 0.84, green: 0.22, blue: 0.18).opacity(0.9)))

            var topFin = Path()
            topFin.move(to: CGPoint(x: -36, y: -14))
            topFin.addLine(to: CGPoint(x: -54, y: -27))
            topFin.addLine(to: CGPoint(x: -52, y: -8))
            topFin.closeSubpath()
            ctx.fill(topFin, with: .color(Color(red: 0.58, green: 0.62, blue: 0.70)))
            ctx.stroke(topFin, with: .color(outline), lineWidth: 1.2)

            var bottomFin = Path()
            bottomFin.move(to: CGPoint(x: -36, y: 14))
            bottomFin.addLine(to: CGPoint(x: -54, y: 26))
            bottomFin.addLine(to: CGPoint(x: -52, y: 8))
            bottomFin.closeSubpath()
            ctx.fill(bottomFin, with: .color(Color(red: 0.50, green: 0.54, blue: 0.62)))
            ctx.stroke(bottomFin, with: .color(outline), lineWidth: 1.2)

            ctx.stroke(hull, with: .color(outline), lineWidth: 1.6)

            // Underside gondola cabin
            let gondola = Path(roundedRect: CGRect(x: -14, y: 19, width: 28, height: 9), cornerRadius: 3)
            ctx.fill(gondola, with: .color(Color(red: 0.28, green: 0.30, blue: 0.36)))
            ctx.stroke(gondola, with: .color(outline), lineWidth: 1.1)
            for wx in [CGFloat(-8), -1, 6] {
                ctx.fill(Path(CGRect(x: wx, y: 22, width: 3.5, height: 3)), with: .color(Color(red: 1.0, green: 0.88, blue: 0.45)))
            }

            // HP pips when damaged
            if balloon.hp < balloon.maxHP {
                let totalW = CGFloat(balloon.maxHP) * 10.0 - 3.0
                let startX = -totalW * 0.5
                for i in 0..<balloon.maxHP {
                    let pip = Path(CGRect(x: startX + CGFloat(i) * 10.0, y: 33, width: 7, height: 4))
                    let fill: Color = i < balloon.hp ? Color(red: 0.98, green: 0.82, blue: 0.16) : Color.black.opacity(0.45)
                    ctx.fill(pip, with: .color(fill))
                    ctx.stroke(pip, with: .color(outline), lineWidth: 0.7)
                }
            }
        } else {
            // Striped red/cream observation barrage balloon + basket
            let bulb = Path(ellipseIn: CGRect(x: -26, y: -16, width: 52, height: 32))
            ctx.fill(bulb, with: .color(Color(red: 0.88, green: 0.24, blue: 0.18)))

            let creamBand = Path(CGRect(x: -8, y: -15.5, width: 16, height: 31))
            var clipped = ctx
            clipped.clip(to: bulb)
            clipped.fill(creamBand, with: .color(Color(red: 0.98, green: 0.92, blue: 0.76)))

            let highlight = Path(ellipseIn: CGRect(x: -18, y: -12, width: 36, height: 9))
            clipped.fill(highlight, with: .color(Color.white.opacity(0.32)))

            // Stabilizer tail fins
            var topFin = Path()
            topFin.move(to: CGPoint(x: -18, y: -12))
            topFin.addLine(to: CGPoint(x: -31, y: -21))
            topFin.addLine(to: CGPoint(x: -28, y: -6))
            topFin.closeSubpath()
            ctx.fill(topFin, with: .color(Color(red: 0.72, green: 0.18, blue: 0.14)))
            ctx.stroke(topFin, with: .color(outline), lineWidth: 1.1)

            var bottomFin = Path()
            bottomFin.move(to: CGPoint(x: -18, y: 12))
            bottomFin.addLine(to: CGPoint(x: -31, y: 20))
            bottomFin.addLine(to: CGPoint(x: -28, y: 6))
            bottomFin.closeSubpath()
            ctx.fill(bottomFin, with: .color(Color(red: 0.72, green: 0.18, blue: 0.14)))
            ctx.stroke(bottomFin, with: .color(outline), lineWidth: 1.1)

            ctx.stroke(bulb, with: .color(outline), lineWidth: 1.5)

            // Tether lines + woven basket
            var leftLine = Path()
            leftLine.move(to: CGPoint(x: -7, y: 14))
            leftLine.addLine(to: CGPoint(x: -4, y: 25))
            var rightLine = Path()
            rightLine.move(to: CGPoint(x: 7, y: 14))
            rightLine.addLine(to: CGPoint(x: 4, y: 25))
            ctx.stroke(leftLine, with: .color(outline.opacity(0.8)), lineWidth: 1.0)
            ctx.stroke(rightLine, with: .color(outline.opacity(0.8)), lineWidth: 1.0)

            let basket = Path(roundedRect: CGRect(x: -6, y: 24, width: 12, height: 8), cornerRadius: 1.5)
            ctx.fill(basket, with: .color(Color(red: 0.60, green: 0.40, blue: 0.20)))
            ctx.stroke(basket, with: .color(outline), lineWidth: 1.0)
        }
    }
}
