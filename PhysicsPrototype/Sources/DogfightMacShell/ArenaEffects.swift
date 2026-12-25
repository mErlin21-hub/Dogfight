import SwiftUI
import DogfightPhysics

enum ArenaParticleKind {
    case smoke
    case contrail
    case spark
    case debris
    case cloudWake
    case muzzleFlash
}

struct ArenaParticle {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var age: Double = 0
    var lifetime: Double
    var size: Double
    var color: Color
    var kind: ArenaParticleKind
}

struct ArenaCallout {
    var x: Double
    var y: Double
    var text: String
    var color: Color
    var age: Double = 0
    var lifetime: Double = 1.15
}

@MainActor
final class ArenaEffectsEngine {
    private(set) var particles: [ArenaParticle] = []
    private(set) var callouts: [ArenaCallout] = []
    private(set) var shakeOffset: CGSize = .zero
    private(set) var lightningAlpha: Double = 0
    private(set) var windsockPhase: Double = 0
    var cloudOccupancy: [Int: Bool] = [:]

    private var shakeIntensity: Double = 0
    private var lightningCooldown: Double = 5.5
    private var lightningTimer: Double = 0
    private var trailTick = 0
    private var rngState: UInt64 = 0xA2E4A5
    private let maxParticles = 220

    func reset() {
        particles.removeAll(keepingCapacity: true)
        callouts.removeAll(keepingCapacity: true)
        cloudOccupancy.removeAll()
        shakeIntensity = 0
        shakeOffset = .zero
        lightningAlpha = 0
        lightningTimer = 0
        lightningCooldown = 5.5
        trailTick = 0
    }

    func emitCallout(at position: Vector2, text: String, color: Color) {
        callouts.append(ArenaCallout(x: position.x, y: position.y + 18, text: text, color: color))
    }

    func emitMuzzleFlash(at position: Vector2, velocity: Vector2) {
        append(ArenaParticle(
            x: position.x,
            y: position.y,
            vx: velocity.x * 0.04,
            vy: velocity.y * 0.04,
            lifetime: 0.09,
            size: 10,
            color: Color(red: 1.0, green: 0.94, blue: 0.55),
            kind: .muzzleFlash
        ))
        for _ in 0..<2 {
            append(ArenaParticle(
                x: position.x,
                y: position.y,
                vx: randomRange(-60, 60) - velocity.x * 0.06,
                vy: randomRange(10, 75),
                lifetime: randomRange(0.28, 0.45),
                size: 2.5,
                color: Color(red: 1.0, green: 0.80, blue: 0.25),
                kind: .spark
            ))
        }
    }

    func emitStallPuff(at position: Vector2, velocity: Vector2) {
        for _ in 0..<3 {
            append(ArenaParticle(
                x: position.x + randomRange(-10, 10),
                y: position.y + randomRange(-8, 8),
                vx: -velocity.x * 0.25 + randomRange(-24, 24),
                vy: randomRange(8, 38),
                lifetime: randomRange(0.42, 0.72),
                size: randomRange(5, 9),
                color: Color(red: 0.16, green: 0.16, blue: 0.18),
                kind: .smoke
            ))
        }
    }

    func emitFlightTrails(for plane: CombatPlaneState) {
        guard plane.isAlive, let orig = plane.originalFlight, orig.mode == .flight else { return }
        trailTick += 1
        if orig.speed < 0x01C0 && trailTick % 5 == 0 {
            append(ArenaParticle(
                x: plane.flight.position.x + randomRange(-6, 6),
                y: plane.flight.position.y + randomRange(-4, 4),
                vx: -plane.flight.velocity.x * 0.4 + randomRange(-12, 12),
                vy: randomRange(6, 22),
                lifetime: 0.45,
                size: 5.5,
                color: Color(red: 0.20, green: 0.20, blue: 0.22),
                kind: .smoke
            ))
        } else if orig.speed > 0x0260 && trailTick % 2 == 0 {
            append(ArenaParticle(
                x: plane.flight.position.x - cos(plane.flight.angle) * 18,
                y: plane.flight.position.y - sin(plane.flight.angle) * 18,
                vx: randomRange(-8, 8),
                vy: randomRange(-8, 8),
                lifetime: 0.36,
                size: 3.5,
                color: Color.white.opacity(0.65),
                kind: .contrail
            ))
        }
    }

    func emitCloudWake(at position: Vector2, velocity: Vector2) {
        for _ in 0..<5 {
            append(ArenaParticle(
                x: position.x + randomRange(-16, 16),
                y: position.y + randomRange(-10, 10),
                vx: velocity.x * 0.35 + randomRange(-36, 36),
                vy: randomRange(-24, 24),
                lifetime: randomRange(0.45, 0.78),
                size: randomRange(9, 15),
                color: Color.white.opacity(0.55),
                kind: .cloudWake
            ))
        }
    }

    func emitExplosion(at position: Vector2, color: Color, heavy: Bool) {
        let count = heavy ? 22 : 14
        shakeIntensity = max(shakeIntensity, heavy ? 6.5 : 3.8)
        for i in 0..<count {
            let angle = randomRange(0, .pi * 2)
            let speed = randomRange(35, heavy ? 240 : 175)
            let isSmoke = i % 3 == 0
            append(ArenaParticle(
                x: position.x,
                y: position.y,
                vx: cos(angle) * speed,
                vy: sin(angle) * speed + (isSmoke ? 24 : 40),
                lifetime: isSmoke ? randomRange(0.65, 1.15) : randomRange(0.40, 0.88),
                size: isSmoke ? randomRange(9, 16) : randomRange(3.5, 6.5),
                color: isSmoke
                    ? Color(red: 0.18, green: 0.16, blue: 0.16)
                    : (i % 2 == 0 ? color : Color(red: 1.0, green: 0.78, blue: 0.22)),
                kind: isSmoke ? .smoke : .debris
            ))
        }
    }

    func step(dt: Double, theme: SkyTheme, windStrength: Double) {
        let absWind = abs(windStrength)
        let windSpeed = 1.6 + absWind * 9.0 + (theme == .stormFront ? 2.5 : 0.0)
        windsockPhase += dt * windSpeed

        if shakeIntensity > 0.1 {
            shakeOffset = CGSize(
                width: randomRange(-shakeIntensity, shakeIntensity),
                height: randomRange(-shakeIntensity, shakeIntensity)
            )
            shakeIntensity *= pow(0.015, dt)
        } else {
            shakeIntensity = 0
            shakeOffset = .zero
        }

        if theme.supportsLightning {
            if lightningTimer > 0 {
                lightningTimer = max(0, lightningTimer - dt)
                let progress = lightningTimer / 0.36
                if progress > 0.72 || (progress > 0.30 && progress < 0.48) {
                    lightningAlpha = 0.55 * progress
                } else {
                    lightningAlpha = 0.08 * progress
                }
            } else {
                lightningAlpha = 0
                lightningCooldown -= dt
                if lightningCooldown <= 0 {
                    lightningTimer = 0.36
                    lightningCooldown = randomRange(4.8, 9.5)
                }
            }
        } else {
            lightningAlpha = 0
            lightningTimer = 0
        }

        for index in particles.indices.reversed() {
            particles[index].age += dt
            if particles[index].age >= particles[index].lifetime {
                particles.remove(at: index)
                continue
            }
            particles[index].x += particles[index].vx * dt
            particles[index].y += particles[index].vy * dt
            switch particles[index].kind {
            case .debris, .spark:
                particles[index].vy -= 260 * dt
            case .smoke, .cloudWake:
                particles[index].vx *= 0.96
                particles[index].vy *= 0.96
                particles[index].size += 12 * dt
            case .contrail, .muzzleFlash:
                break
            }
        }

        for index in callouts.indices.reversed() {
            callouts[index].age += dt
            if callouts[index].age >= callouts[index].lifetime {
                callouts.remove(at: index)
                continue
            }
            callouts[index].y += 42 * dt
        }
    }

    func draw(
        in context: GraphicsContext,
        size: CGSize,
        runwayCenterY: CGFloat,
        altitudeScale: Double,
        groundAltitude: Double,
        xScale: Double
    ) {
        for particle in particles {
            let progress = particle.age / max(0.001, particle.lifetime)
            let alpha = max(0, 1.0 - progress)
            let point = CGPoint(
                x: particle.x * xScale,
                y: runwayCenterY - ((particle.y - groundAltitude) * altitudeScale)
            )
            let radius = CGFloat(particle.size * 0.5)
            let rect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
            switch particle.kind {
            case .debris:
                context.fill(Path(rect), with: .color(particle.color.opacity(alpha)))
            default:
                context.fill(Path(ellipseIn: rect), with: .color(particle.color.opacity(alpha * (particle.kind == .smoke ? 0.52 : 0.85))))
            }
        }

        for callout in callouts {
            let progress = callout.age / max(0.001, callout.lifetime)
            let alpha = max(0, 1.0 - progress * progress)
            let point = CGPoint(
                x: callout.x * xScale,
                y: runwayCenterY - ((callout.y - groundAltitude) * altitudeScale)
            )
            let label = Text(callout.text)
                .font(.system(size: callout.text.contains("LIFE") ? 18 : 14, weight: .black, design: .monospaced))
                .foregroundStyle(callout.color.opacity(alpha))
            context.draw(label, at: point)
        }
    }

    private func append(_ particle: ArenaParticle) {
        if particles.count >= maxParticles {
            particles.removeFirst(particles.count - maxParticles + 1)
        }
        particles.append(particle)
    }

    private func randomRange(_ low: Double, _ high: Double) -> Double {
        rngState = rngState &* 6364136223846793005 &+ 1
        let raw = Double(rngState >> 11) / Double(1 << 53)
        return low + (high - low) * raw
    }
}
