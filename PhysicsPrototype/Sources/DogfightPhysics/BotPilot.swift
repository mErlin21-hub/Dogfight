import Foundation

/// Deterministic-when-seeded, smooth, high-altitude-capable AI pilot for Dogfight Arena.
///
/// Turn sign convention (verified against `FlightModelOriginal.headingTable`):
/// - `turn = -1` (`turnControl = -4`) decreases `heading` and **increases** math `flight.angle` (CCW).
/// - `turn = +1` (`turnControl = +4`) increases `heading` and **decreases** math `flight.angle` (CW).
///
/// Speed delta table (`FlightModelOriginal.turnDeltaTable`):
/// `[0, 0, -1, -3, -1, 0, 0, 0, 1, 3, 1, 0]` — shallow climbs (nibbles 1 and 5, ±30°)
/// have zero speed loss, so bots can smoothly climb across the entire 240–880 sky.
public enum BotDifficulty: String, CaseIterable, Equatable, Sendable {
    case easy
    case normal
    case ace

    public var label: String {
        switch self {
        case .easy: return "AI BOT · EASY"
        case .normal: return "AI BOT · NORMAL"
        case .ace: return "AI BOT · ACE"
        }
    }

    public var shortTag: String {
        switch self {
        case .easy: return "EASY"
        case .normal: return "BOT"
        case .ace: return "ACE"
        }
    }

    fileprivate var reactionRange: (Int, Int) {
        switch self {
        case .easy: return (16, 24)
        case .normal: return (10, 17)
        case .ace: return (6, 10)
        }
    }

    fileprivate var aimDriftAmplitude: Double {
        switch self {
        case .easy: return 0.22
        case .normal: return 0.10
        case .ace: return 0.04
        }
    }

    fileprivate var leadMultiplier: Double {
        switch self {
        case .easy: return 0.55
        case .normal: return 1.0
        case .ace: return 1.2
        }
    }

    fileprivate var fireCooldownRange: (Int, Int) {
        switch self {
        case .easy: return (38, 68)
        case .normal: return (22, 46)
        case .ace: return (12, 24)
        }
    }

    fileprivate var recoveryFireCooldownRange: (Int, Int) {
        switch self {
        case .easy: return (28, 46)
        case .normal: return (16, 30)
        case .ace: return (10, 18)
        }
    }

    fileprivate var zoomRange: (Double, Double) {
        switch self {
        case .easy: return (0.22, 0.40)
        case .normal: return (0.28, 0.58)
        case .ace: return (0.45, 0.72)
        }
    }
}

public struct BotPilot: Sendable {
    private enum Maneuver: Sendable {
        case climbOut(targetY: Double, ticksLeft: Int)
        case highZoom(targetY: Double, ticksLeft: Int)
        case pursue(targetID: Int?, ticksLeft: Int)
        case sweepingTurn(dir: Double, ticksLeft: Int)
        case cruise(targetY: Double, ticksLeft: Int)
        case evade(targetAngle: Double, ticksLeft: Int)
    }

    private struct BotBrain: Sendable {
        var rng: UInt64
        var hasLaunchedOnce: Bool = false
        var lastMode: FlightOriginalMode = .inactive
        var launchDelayTicks: Int = 0
        var extraRunwaySpeed: Int = 0

        // Personality traits rolled deterministically per match seed + playerID
        var preferredAltitude: Double = 600
        var zoomTendency: Double = 0.35
        var reactionTicks: Int = 13

        // Maneuver state machine
        var maneuver: Maneuver = .cruise(targetY: 600, ticksLeft: 30)

        // Smooth turn-commitment / anti-twitch timers
        var heldTurn: Double = 0
        var lastNonZeroTurn: Double = 0
        var turnLockTicks: Int = 0
        var straightLockTicks: Int = 0
        var reversalCooldownTicks: Int = 0
        var reactionCooldown: Int = 0

        // Firing cadence
        var burstRemaining: Int = 0
        var fireCooldownTicks: Int = 18
        var aimPhase: Double = 0

        mutating func nextRandom() -> UInt64 {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            return rng
        }

        mutating func randomInt(_ low: Int, _ high: Int) -> Int {
            guard high > low else { return low }
            let span = UInt64(high - low + 1)
            return low + Int((nextRandom() >> 17) % span)
        }

        mutating func randomDouble(_ low: Double, _ high: Double) -> Double {
            let unit = Double(nextRandom() >> 11) / Double(1 << 53)
            return low + (high - low) * unit
        }
    }

    private static let hangarBands: [(minX: Double, maxX: Double)] = [
        (0, 140),
        (830, 1090),
        (1780, 1920)
    ]
    private static let arenaWidth = 1920.0
    private static let halfArenaWidth = 960.0

    public var seed: UInt64
    private var brains: [Int: BotBrain] = [:]
    private var launchSchedule: [Int: Int] = [:]

    public init(seed: UInt64 = 0x9E3779B97F4A7C15) {
        self.seed = seed
    }

    public mutating func reset(seed: UInt64? = nil) {
        if let seed {
            self.seed = seed
        }
        brains.removeAll()
        launchSchedule.removeAll()
    }

    public mutating func decideInput(
        for playerID: Int,
        state: CombatState,
        teamPlay: Bool = false,
        difficulty: BotDifficulty = .normal,
        tick: Int = 0
    ) -> CombatInput {
        guard let me = state.planes.first(where: { $0.playerID == playerID }), me.isAlive else {
            return CombatInput()
        }

        ensureLaunchSchedule()

        if brains[playerID] == nil {
            let mixedSeed = seed
                ^ (UInt64(bitPattern: Int64(playerID + 1)) &* 0xBF58476D1CE4E5B9)
                ^ 0x94D049BB133111EB
            var brain = BotBrain(rng: mixedSeed)
            brain.preferredAltitude = brain.randomDouble(500, 820)
            brain.zoomTendency = brain.randomDouble(difficulty.zoomRange.0, difficulty.zoomRange.1)
            brain.reactionTicks = brain.randomInt(difficulty.reactionRange.0, difficulty.reactionRange.1)
            brain.extraRunwaySpeed = brain.randomInt(0, 20)
            brain.aimPhase = brain.randomDouble(0, .pi * 2)
            brain.fireCooldownTicks = brain.randomInt(difficulty.fireCooldownRange.0, difficulty.fireCooldownRange.1)
            brains[playerID] = brain
        }

        if let orig = me.originalFlight {
            var brain = brains[playerID]!
            let input = decideOriginalInput(
                me: me,
                orig: orig,
                state: state,
                teamPlay: teamPlay,
                difficulty: difficulty,
                tick: tick,
                brain: &brain
            )
            brain.lastMode = orig.mode
            brains[playerID] = brain
            return input
        }

        var brain = brains[playerID]!
        let input = decideLegacyInput(me: me, state: state, teamPlay: teamPlay, difficulty: difficulty, tick: tick, brain: &brain)
        brains[playerID] = brain
        return input
    }

    private mutating func ensureLaunchSchedule() {
        guard launchSchedule.isEmpty else { return }
        var rng = seed ^ 0xD6E8FEB86659FD93
        func nextRand() -> UInt64 {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            return rng
        }
        func randInt(_ low: Int, _ high: Int) -> Int {
            low + Int((nextRand() >> 17) % UInt64(high - low + 1))
        }

        var order = [0, 1, 2, 3]
        for i in stride(from: order.count - 1, through: 1, by: -1) {
            let j = Int((nextRand() >> 19) % UInt64(i + 1))
            order.swapAt(i, j)
        }

        let slots: [(Int, Int)] = [(6, 16), (26, 40), (50, 66), (76, 92)]
        for (slotIndex, playerID) in order.enumerated() {
            let range = slots[slotIndex]
            launchSchedule[playerID] = randInt(range.0, range.1)
        }
    }

    private func decideOriginalInput(
        me: CombatPlaneState,
        orig: FlightOriginalState,
        state: CombatState,
        teamPlay: Bool,
        difficulty: BotDifficulty,
        tick: Int,
        brain: inout BotBrain
    ) -> CombatInput {
        switch orig.mode {
        case .inactive, .exploding:
            brain.heldTurn = 0
            brain.lastNonZeroTurn = 0
            brain.turnLockTicks = 0
            brain.straightLockTicks = 0
            brain.reversalCooldownTicks = 0
            brain.burstRemaining = 0
            return CombatInput()

        case .prelaunch:
            if brain.lastMode != .prelaunch {
                if !brain.hasLaunchedOnce {
                    brain.launchDelayTicks = launchSchedule[me.playerID] ?? 12
                    brain.hasLaunchedOnce = true
                } else {
                    brain.launchDelayTicks = brain.randomInt(20, 65)
                }
                brain.extraRunwaySpeed = brain.randomInt(0, 20)
                brain.heldTurn = 0
                brain.lastNonZeroTurn = 0
                brain.turnLockTicks = 0
                brain.straightLockTicks = 0
                brain.reversalCooldownTicks = 0
                brain.burstRemaining = 0
            }

            if brain.launchDelayTicks > 0 {
                brain.launchDelayTicks -= 1
                return CombatInput()
            }
            return CombatInput(
                flight: FlightInput(turn: 0, thrusting: true, firePressed: true),
                fire: true
            )

        case .runway:
            let baseThreshold = 0x0180 + (abs(me.playerID) % 2) * 0x001E + brain.extraRunwaySpeed
            let airborneOverhead = isAirbornePlaneAboveOrAhead(me: me, in: state, maxDist: 175)
            let canLiftOff = orig.speed >= baseThreshold && (!airborneOverhead || orig.speed >= 0x0260)

            if !canLiftOff {
                brain.heldTurn = 0
                return CombatInput(
                    flight: FlightInput(turn: 0, thrusting: true, firePressed: false),
                    fire: false
                )
            }

            let nibble = Int(orig.heading >> 4)
            let liftTurn: Double
            if nibble == 6 {
                liftTurn = -1
            } else if nibble == 0 {
                liftTurn = 1
            } else {
                liftTurn = -1
            }
            let targetY = brain.randomDouble(460, 780)
            brain.maneuver = .climbOut(targetY: targetY, ticksLeft: brain.randomInt(55, 95))
            brain.heldTurn = liftTurn
            brain.lastNonZeroTurn = liftTurn
            brain.turnLockTicks = 6
            brain.straightLockTicks = 0
            return CombatInput(
                flight: FlightInput(turn: liftTurn, thrusting: true, firePressed: false),
                fire: false
            )

        case .recovery:
            brain.burstRemaining = 0
            brain.turnLockTicks = 0
            brain.straightLockTicks = 0
            brain.reversalCooldownTicks = 0
            if brain.lastMode != .recovery {
                brain.fireCooldownTicks = min(brain.fireCooldownTicks, 2)
            }
            if brain.fireCooldownTicks > 0 { brain.fireCooldownTicks -= 1 }

            // Shortest angular path to heading nibble 9 (straight down, vector (0, +8)).
            let current = Int(orig.heading >> 4)
            let cwSteps = (9 - current + 12) % 12
            let turn: Double
            if cwSteps == 0 {
                turn = 0
            } else if cwSteps <= 6 {
                turn = 1
            } else {
                turn = -1
            }
            brain.heldTurn = turn

            // Take opportunistic shots when an enemy crosses in front of our nose while recovering.
            var shouldFire = false
            if brain.fireCooldownTicks == 0 {
                let myTeam = CombatModel.teamID(for: me.playerID)
                for other in state.planes where other.playerID != me.playerID && other.isAlive {
                    if teamPlay && CombatModel.teamID(for: other.playerID) == myTeam {
                        continue
                    }
                    let vec = computeWrappedVector(from: me.flight.position, to: other.flight.position)
                    let dist = hypot(vec.dx, vec.dy)
                    guard dist < 740,
                          abs(wrapAngle(atan2(vec.dy, vec.dx) - me.flight.angle)) < 0.28,
                          !(teamPlay && isTeammateInCone(me: me, in: state, maxDist: dist, maxAngle: 0.24)) else {
                        continue
                    }
                    shouldFire = true
                    brain.fireCooldownTicks = brain.randomInt(
                        difficulty.recoveryFireCooldownRange.0,
                        difficulty.recoveryFireCooldownRange.1
                    )
                    break
                }
            }

            if !shouldFire && brain.fireCooldownTicks == 0 {
                for balloon in state.balloons where balloon.isAlive {
                    let vec = computeWrappedVector(from: me.flight.position, to: balloon.position)
                    let dist = hypot(vec.dx, vec.dy)
                    guard dist < 740,
                          abs(wrapAngle(atan2(vec.dy, vec.dx) - me.flight.angle)) < 0.28 else {
                        continue
                    }
                    shouldFire = true
                    brain.fireCooldownTicks = brain.randomInt(
                        difficulty.recoveryFireCooldownRange.0,
                        difficulty.recoveryFireCooldownRange.1
                    )
                    break
                }
            }

            return CombatInput(
                flight: FlightInput(turn: turn, thrusting: shouldFire, firePressed: shouldFire),
                fire: shouldFire
            )

        case .flight:
            return decideFlightInput(
                me: me,
                orig: orig,
                state: state,
                teamPlay: teamPlay,
                difficulty: difficulty,
                tick: tick,
                brain: &brain
            )
        }
    }

    private func decideFlightInput(
        me: CombatPlaneState,
        orig: FlightOriginalState,
        state: CombatState,
        teamPlay: Bool,
        difficulty: BotDifficulty,
        tick: Int,
        brain: inout BotBrain
    ) -> CombatInput {
        let pos = me.flight.position
        let angle = me.flight.angle
        let facesRight = cos(angle) >= 0
        let nibble = Int(orig.heading >> 4)

        if brain.turnLockTicks > 0 { brain.turnLockTicks -= 1 }
        if brain.straightLockTicks > 0 { brain.straightLockTicks -= 1 }
        if brain.reversalCooldownTicks > 0 { brain.reversalCooldownTicks -= 1 }
        if brain.reactionCooldown > 0 { brain.reactionCooldown -= 1 }
        if brain.fireCooldownTicks > 0 { brain.fireCooldownTicks -= 1 }

        // If just exited stall recovery, smoothly level out / zoom back into preferred altitude.
        if brain.lastMode == .recovery {
            brain.maneuver = .highZoom(targetY: brain.randomDouble(560, 820), ticksLeft: brain.randomInt(60, 100))
            brain.straightLockTicks = 0
        }

        // Decrement active maneuver timer.
        tickManeuverTimer(&brain.maneuver)

        // 1. Proactive CPA mid-air collision avoidance.
        if let evadeAngle = computeCollisionAvoidanceAngle(me: me, in: state, facesRight: facesRight) {
            let needsFreshEvade: Bool
            if case .evade(_, let left) = brain.maneuver {
                needsFreshEvade = left < 10
            } else {
                needsFreshEvade = true
            }
            if needsFreshEvade {
                brain.maneuver = .evade(targetAngle: evadeAngle, ticksLeft: brain.randomInt(22, 34))
            }
        }

        let planeTarget = selectTarget(for: me, in: state, teamPlay: teamPlay, brain: &brain)
        let balloonTarget = selectBalloonTarget(for: me, in: state)
        var hasAimTarget = false
        var targetDist: Double = .greatestFiniteMagnitude
        var aimErr: Double = .pi
        var targetIsAirborne = false
        var headOnClose = false
        var directTargetAngle = angle

        let preferBalloon: Bool = {
            guard balloonTarget != nil else { return false }
            guard let pt = planeTarget else { return true }
            let pVec = computeWrappedVector(from: pos, to: pt.flight.position)
            let bVec = computeWrappedVector(from: pos, to: balloonTarget!.position)
            return hypot(bVec.dx, bVec.dy) < hypot(pVec.dx, pVec.dy) * 0.9
        }()

        if preferBalloon, let balloon = balloonTarget {
            hasAimTarget = true
            targetIsAirborne = true
            let vec = computeWrappedVector(from: pos, to: balloon.position)
            targetDist = hypot(vec.dx, vec.dy)
            directTargetAngle = atan2(vec.dy, vec.dx)
            aimErr = wrapAngle(directTargetAngle - angle)
        } else if let target = planeTarget {
            hasAimTarget = true
            targetIsAirborne = target.phase == .flying || target.phase == .recovery
            let vec = computeWrappedVector(from: pos, to: target.flight.position)
            targetDist = hypot(vec.dx, vec.dy)
            let leadTime = min(0.35, targetDist / 980.0) * difficulty.leadMultiplier
            let predicted = Vector2(
                x: target.flight.position.x + target.flight.velocity.x * leadTime * 10.0,
                y: target.flight.position.y + target.flight.velocity.y * leadTime * 10.0
            )
            let aimVec = computeWrappedVector(from: pos, to: predicted)
            directTargetAngle = atan2(aimVec.dy, aimVec.dx)
            aimErr = wrapAngle(directTargetAngle - angle)

            let velDot = me.flight.velocity.x * target.flight.velocity.x + me.flight.velocity.y * target.flight.velocity.y
            headOnClose = targetIsAirborne && targetDist < 220 && velDot < 0
        }

        let target = planeTarget

        if headOnClose {
            if case .evade = brain.maneuver {
                // Keep committed to current break.
            } else {
                let breakUp = pos.y < 320 || (pos.y <= 760 && (me.playerID % 2 == 0))
                let evadeAngle = breakUp
                    ? (facesRight ? 0.56 : (.pi - 0.56))
                    : (facesRight ? -0.56 : -(.pi - 0.56))
                brain.maneuver = .evade(targetAngle: evadeAngle, ticksLeft: brain.randomInt(20, 32))
            }
        }

        // Advance maneuver state machine when current maneuver completes.
        maybeTransitionManeuver(pos: pos, target: target, brain: &brain)

        // 2. Survival overrides (can interrupt straight locks, still respect smooth reversal & turn commit).
        let isSteepClimb = (nibble == 2 || nibble == 3 || nibble == 4)
        var urgentDesiredAngle: Double?
        if sin(angle) < -0.5 && pos.y < 490 {
            urgentDesiredAngle = facesRight ? 0.50 : (.pi - 0.50)
        } else if pos.y < 180 {
            urgentDesiredAngle = facesRight ? 0.54 : (.pi - 0.54)
        } else if case .evade(let evadeAngle, _) = brain.maneuver {
            urgentDesiredAngle = evadeAngle
        } else if isNearGroundOrHangar(pos: pos, angle: angle) {
            urgentDesiredAngle = facesRight ? 0.54 : (.pi - 0.54)
        } else if pos.y > 885 && sin(angle) > 0.1 {
            urgentDesiredAngle = facesRight ? -0.45 : -(.pi - 0.45)
        } else if isSteepClimb && orig.speed < 0x01A2 {
            // Only ease out of a *steep* slow climb; shallow ±30° climbs lose zero speed!
            urgentDesiredAngle = facesRight ? 0.25 : (.pi - 0.25)
        }

        let desiredRawTurn: Double
        var isUrgent = false
        var forceSweepingTurn = false
        var exactHoldZero = false

        if let urgentAngle = urgentDesiredAngle {
            isUrgent = true
            // When climbing out of danger (urgentAngle > 0), lock cleanly onto zero-drag
            // nibble 5 (right) or nibble 1 (left) so low-speed planes never overshoot and stall.
            if sin(urgentAngle) > 0.2 && orig.speed < 0x01C0 && ((facesRight && nibble == 5) || (!facesRight && nibble == 1)) {
                exactHoldZero = true
                desiredRawTurn = 0
            } else {
                let err = wrapAngle(urgentAngle - angle)
                desiredRawTurn = rawTurnWithHysteresis(err: err, currentHeld: brain.heldTurn)
            }
        } else {
            switch brain.maneuver {
            case .climbOut(let targetY, _), .highZoom(let targetY, _):
                // Lock cleanly onto the zero-drag shallow climb buckets (nibble 5 right, nibble 1 left)
                // so a fresh takeoff at speed 0x0180 NEVER overshoots into steep nibbles 4/2 and stalls!
                let dy = targetY - pos.y
                if dy > 30 {
                    if (facesRight && nibble == 5) || (!facesRight && nibble == 1) {
                        exactHoldZero = true
                        desiredRawTurn = 0
                    } else if facesRight {
                        // Rotate toward nibble 5: below 5 (6,7,8) -> CCW (-1), steep (4,3,2) -> CW (+1)
                        desiredRawTurn = (nibble >= 2 && nibble <= 4) ? 1 : -1
                    } else {
                        // Rotate toward nibble 1: nibble 0/11/10 -> CW (+1), steep (2,3,4) -> CCW (-1)
                        desiredRawTurn = (nibble >= 2 && nibble <= 4) ? -1 : 1
                    }
                } else if dy < -60 {
                    let desired = facesRight ? -0.35 : -(.pi - 0.35)
                    let err = wrapAngle(desired - angle)
                    desiredRawTurn = rawTurnWithHysteresis(err: err, currentHeld: brain.heldTurn)
                } else {
                    let desired = facesRight ? 0.0 : .pi
                    let err = wrapAngle(desired - angle)
                    desiredRawTurn = rawTurnWithHysteresis(err: err, currentHeld: brain.heldTurn)
                }

            case .sweepingTurn(let dir, _):
                forceSweepingTurn = true
                desiredRawTurn = dir

            case .cruise(let targetY, _):
                let dy = targetY - pos.y
                let desiredPitch = max(-0.50, min(0.50, dy / 280.0))
                let desired = facesRight ? desiredPitch : (desiredPitch >= 0 ? .pi - desiredPitch : -(.pi + desiredPitch))
                let err = wrapAngle(desired - angle)
                desiredRawTurn = rawTurnWithHysteresis(err: err, currentHeld: brain.heldTurn)

            case .pursue:
                if brain.reactionCooldown > 0 {
                    desiredRawTurn = brain.heldTurn
                } else {
                    brain.reactionCooldown = brain.randomInt(difficulty.reactionRange.0, difficulty.reactionRange.1)
                    let desiredAngle: Double
                    if hasAimTarget {
                        let slowDrift = sin(Double(tick) * 0.02 + brain.aimPhase) * difficulty.aimDriftAmplitude
                        desiredAngle = directTargetAngle + slowDrift
                    } else {
                        let dy = brain.preferredAltitude - pos.y
                        desiredAngle = atan2(dy, facesRight ? 420.0 : -420.0)
                    }
                    let err = wrapAngle(desiredAngle - angle)
                    desiredRawTurn = rawTurnWithHysteresis(err: err, currentHeld: brain.heldTurn)
                }

            case .evade(let evadeAngle, _):
                isUrgent = true
                let err = wrapAngle(evadeAngle - angle)
                desiredRawTurn = rawTurnWithHysteresis(err: err, currentHeld: brain.heldTurn)
            }
        }

        let turn: Double
        if exactHoldZero {
            if brain.heldTurn != 0 {
                brain.reversalCooldownTicks = max(brain.reversalCooldownTicks, 3)
            }
            brain.heldTurn = 0
            brain.turnLockTicks = 0
            turn = 0
        } else {
            turn = applyTurnSmoothing(
                desired: desiredRawTurn,
                isUrgent: isUrgent,
                forceSweepingTurn: forceSweepingTurn,
                brain: &brain
            )
        }

        // 3. Natural short-burst firing.
        let inSafeFireState: Bool
        switch brain.maneuver {
        case .climbOut, .evade:
            inSafeFireState = false
        case .highZoom, .pursue, .sweepingTurn, .cruise:
            inSafeFireState = true
        }

        let canEngage = inSafeFireState
            && hasAimTarget
            && targetIsAirborne
            && targetDist > 130
            && targetDist < 740
            && abs(aimErr) < (difficulty == .ace ? 0.30 : 0.28)
            && !(teamPlay && isTeammateInCone(me: me, in: state, maxDist: targetDist, maxAngle: 0.24))

        var shouldFire = false
        if brain.burstRemaining > 0 {
            if canEngage {
                shouldFire = true
                brain.burstRemaining -= 1
                if brain.burstRemaining == 0 {
                    brain.fireCooldownTicks = brain.randomInt(difficulty.fireCooldownRange.0, difficulty.fireCooldownRange.1)
                }
            } else {
                brain.burstRemaining = 0
                brain.fireCooldownTicks = max(brain.fireCooldownTicks, 14)
            }
        } else if canEngage && brain.fireCooldownTicks == 0 {
            shouldFire = true
            let burstLen = difficulty == .ace ? brain.randomInt(1, 3) : brain.randomInt(1, 2)
            brain.burstRemaining = burstLen - 1
            if brain.burstRemaining == 0 {
                brain.fireCooldownTicks = brain.randomInt(difficulty.fireCooldownRange.0, difficulty.fireCooldownRange.1)
            }
        }

        return CombatInput(
            flight: FlightInput(turn: turn, thrusting: shouldFire, firePressed: shouldFire),
            fire: shouldFire
        )
    }

    private func tickManeuverTimer(_ maneuver: inout Maneuver) {
        switch maneuver {
        case .climbOut(let y, let left):
            maneuver = .climbOut(targetY: y, ticksLeft: max(0, left - 1))
        case .highZoom(let y, let left):
            maneuver = .highZoom(targetY: y, ticksLeft: max(0, left - 1))
        case .pursue(let id, let left):
            maneuver = .pursue(targetID: id, ticksLeft: max(0, left - 1))
        case .sweepingTurn(let dir, let left):
            maneuver = .sweepingTurn(dir: dir, ticksLeft: max(0, left - 1))
        case .cruise(let y, let left):
            maneuver = .cruise(targetY: y, ticksLeft: max(0, left - 1))
        case .evade(let a, let left):
            maneuver = .evade(targetAngle: a, ticksLeft: max(0, left - 1))
        }
    }

    private func maybeTransitionManeuver(pos: Vector2, target: CombatPlaneState?, brain: inout BotBrain) {
        switch brain.maneuver {
        case .climbOut(let targetY, let left):
            if left == 0 || pos.y >= targetY - 25 {
                if brain.randomDouble(0, 1) < brain.zoomTendency {
                    brain.maneuver = .highZoom(targetY: brain.randomDouble(680, 860), ticksLeft: brain.randomInt(55, 95))
                } else {
                    brain.maneuver = .cruise(targetY: brain.randomDouble(480, 800), ticksLeft: brain.randomInt(25, 50))
                }
            }

        case .highZoom(let targetY, let left):
            if left == 0 || pos.y >= targetY - 20 {
                if let target, brain.randomDouble(0, 1) < 0.72 {
                    brain.maneuver = .pursue(targetID: target.playerID, ticksLeft: brain.randomInt(55, 110))
                } else {
                    let dir: Double = brain.randomInt(0, 1) == 0 ? -1 : 1
                    brain.maneuver = .sweepingTurn(dir: dir, ticksLeft: brain.randomInt(14, 26))
                }
            }

        case .evade(_, let left):
            if left == 0 {
                let roll = brain.randomDouble(0, 1)
                if roll < brain.zoomTendency {
                    brain.maneuver = .highZoom(targetY: brain.randomDouble(680, 860), ticksLeft: brain.randomInt(55, 95))
                } else if roll < brain.zoomTendency + 0.30 {
                    brain.maneuver = .cruise(targetY: brain.randomDouble(460, 800), ticksLeft: brain.randomInt(25, 55))
                } else {
                    brain.maneuver = .pursue(targetID: target?.playerID, ticksLeft: brain.randomInt(50, 95))
                }
            }

        case .sweepingTurn(_, let left):
            if left == 0 {
                if pos.y < 520 && brain.randomDouble(0, 1) < brain.zoomTendency + 0.15 {
                    brain.maneuver = .highZoom(targetY: brain.randomDouble(680, 860), ticksLeft: brain.randomInt(55, 95))
                } else if brain.randomDouble(0, 1) < 0.65 {
                    brain.maneuver = .pursue(targetID: target?.playerID, ticksLeft: brain.randomInt(55, 105))
                } else {
                    brain.maneuver = .cruise(targetY: brain.randomDouble(460, 820), ticksLeft: brain.randomInt(25, 55))
                }
            }

        case .cruise(_, let left):
            if left == 0 {
                let roll = brain.randomDouble(0, 1)
                if pos.y < 500 && roll < brain.zoomTendency + 0.25 {
                    brain.maneuver = .highZoom(targetY: brain.randomDouble(680, 860), ticksLeft: brain.randomInt(55, 95))
                } else if roll < 0.22 {
                    let dir: Double = brain.randomInt(0, 1) == 0 ? -1 : 1
                    brain.maneuver = .sweepingTurn(dir: dir, ticksLeft: brain.randomInt(14, 28))
                } else {
                    brain.maneuver = .pursue(targetID: target?.playerID, ticksLeft: brain.randomInt(55, 110))
                }
            }

        case .pursue(_, let left):
            if left == 0 {
                let roll = brain.randomDouble(0, 1)
                if roll < brain.zoomTendency {
                    brain.maneuver = .highZoom(targetY: brain.randomDouble(680, 860), ticksLeft: brain.randomInt(55, 100))
                } else if roll < brain.zoomTendency + 0.28 {
                    let dir: Double = brain.randomInt(0, 1) == 0 ? -1 : 1
                    brain.maneuver = .sweepingTurn(dir: dir, ticksLeft: brain.randomInt(14, 28))
                } else {
                    brain.maneuver = .cruise(targetY: brain.randomDouble(480, 820), ticksLeft: brain.randomInt(25, 55))
                }
            }
        }
    }

    /// Eliminates rapid turn oscillation with locked turns, straight-flight holds, and 3-tick reversal pause.
    private func applyTurnSmoothing(
        desired: Double,
        isUrgent: Bool,
        forceSweepingTurn: Bool,
        brain: inout BotBrain
    ) -> Double {
        // Never instantly reverse +1 <-> -1 without passing through 0 for at least 3 ticks.
        if brain.reversalCooldownTicks > 0 && desired != 0 && desired != brain.lastNonZeroTurn {
            brain.heldTurn = 0
            return 0
        }

        if forceSweepingTurn {
            if brain.heldTurn != 0 && desired != 0 && desired != brain.heldTurn {
                brain.heldTurn = 0
                brain.reversalCooldownTicks = 3
                return 0
            }
            brain.heldTurn = desired
            if desired != 0 {
                brain.lastNonZeroTurn = desired
                brain.turnLockTicks = max(brain.turnLockTicks, 6)
            }
            return desired
        }

        // If already locked into a smooth turn, keep holding it.
        if brain.heldTurn != 0 && brain.turnLockTicks > 0 {
            return brain.heldTurn
        }

        // Transitioning from straight (0) to a turn.
        if brain.heldTurn == 0 {
            if desired == 0 {
                return 0
            }
            if !isUrgent && brain.straightLockTicks > 0 {
                return 0
            }
            if brain.lastNonZeroTurn != 0 && desired != brain.lastNonZeroTurn && brain.reversalCooldownTicks > 0 {
                return 0
            }
            brain.heldTurn = desired
            brain.lastNonZeroTurn = desired
            brain.turnLockTicks = isUrgent ? 6 : brain.randomInt(7, 13)
            return desired
        }

        // Currently turning and turnLockTicks == 0.
        if desired == 0 {
            brain.heldTurn = 0
            brain.straightLockTicks = brain.randomInt(10, 24)
            brain.reversalCooldownTicks = max(brain.reversalCooldownTicks, 3)
            return 0
        }

        if desired != brain.heldTurn {
            // Reversing direction: pause straight for 3 ticks first.
            brain.heldTurn = 0
            brain.straightLockTicks = max(brain.straightLockTicks, 3)
            brain.reversalCooldownTicks = 3
            return 0
        }

        // Continue same direction.
        brain.turnLockTicks = isUrgent ? 6 : brain.randomInt(5, 9)
        return desired
    }

    private func rawTurnWithHysteresis(err: Double, currentHeld: Double) -> Double {
        let absErr = abs(err)
        if currentHeld == 0 {
            if absErr <= 0.45 { return 0 } // ~26° to initiate turn
            return err > 0 ? -1 : 1
        }
        if absErr <= 0.22 { // ~12.5° to release turn
            return 0
        }
        return err > 0 ? -1 : 1
    }

    private func computeCollisionAvoidanceAngle(
        me: CombatPlaneState,
        in state: CombatState,
        facesRight: Bool
    ) -> Double? {
        let myPos = me.flight.position
        let myVel = me.flight.velocity
        var closestThreatScore = Double.greatestFiniteMagnitude
        var bestAngle: Double?

        for other in state.planes where other.playerID != me.playerID && other.isAlive {
            guard other.phase == .flying || other.phase == .recovery else { continue }
            let rel = computeWrappedVector(from: myPos, to: other.flight.position)
            let curDist = hypot(rel.dx, rel.dy)
            let relVx = other.flight.velocity.x - myVel.x
            let relVy = other.flight.velocity.y - myVel.y
            let relSpeedSq = relVx * relVx + relVy * relVy
            let rawT = relSpeedSq > 1e-4 ? -((rel.dx * relVx + rel.dy * relVy) / relSpeedSq) : 0
            let tCPA = max(0.0, min(28.0, rawT))
            let cpaDx = rel.dx + relVx * tCPA
            let cpaDy = rel.dy + relVy * tCPA
            let cpaDist = hypot(cpaDx, cpaDy)

            let immediateDanger = curDist < 185
            let futureDanger = tCPA > 0 && tCPA < 26 && cpaDist < 135
            guard immediateDanger || futureDanger else { continue }

            let score = min(curDist, cpaDist)
            guard score < closestThreatScore else { continue }
            closestThreatScore = score

            let climbAngle = facesRight ? 0.56 : (.pi - 0.56)
            let diveAngle = facesRight ? -0.56 : -(.pi - 0.56)
            let levelAngle = facesRight ? 0.0 : .pi
            if myPos.y < 290 {
                // If already safely above hangars, duck horizontally under the higher oncoming plane
                // instead of forcing both low-altitude planes to climb straight into each other.
                if myPos.y >= 185 && (rel.dy > 15 || (abs(rel.dy) <= 15 && me.playerID % 2 != 0)) {
                    bestAngle = levelAngle
                } else {
                    bestAngle = climbAngle
                }
            } else if myPos.y > 760 {
                bestAngle = diveAngle
            } else if abs(rel.dy) > 20 {
                bestAngle = rel.dy < 0 ? climbAngle : diveAngle
            } else {
                bestAngle = (me.playerID % 2 == 0) ? climbAngle : diveAngle
            }
        }

        // Also avoid colliding with solid barrage balloons and armored Zeppelins.
        for balloon in state.balloons where balloon.isAlive {
            let rel = computeWrappedVector(from: myPos, to: balloon.position)
            let curDist = hypot(rel.dx, rel.dy)
            let relVx = balloon.velocity.x - myVel.x
            let relVy = balloon.velocity.y - myVel.y
            let relSpeedSq = relVx * relVx + relVy * relVy
            let rawT = relSpeedSq > 1e-4 ? -((rel.dx * relVx + rel.dy * relVy) / relSpeedSq) : 0
            let tCPA = max(0.0, min(24.0, rawT))
            let cpaDist = hypot(rel.dx + relVx * tCPA, rel.dy + relVy * tCPA)

            let immediateDanger = curDist < balloon.radius + 145
            let futureDanger = tCPA > 0 && tCPA < 24 && cpaDist < balloon.radius + 95
            guard immediateDanger || futureDanger else { continue }

            let score = min(curDist, cpaDist)
            guard score < closestThreatScore else { continue }
            closestThreatScore = score

            let climbAngle = facesRight ? 0.56 : (.pi - 0.56)
            let diveAngle = facesRight ? -0.56 : -(.pi - 0.56)
            if myPos.y < 320 {
                bestAngle = climbAngle
            } else if myPos.y > 760 {
                bestAngle = diveAngle
            } else {
                bestAngle = rel.dy <= 0 ? climbAngle : diveAngle
            }
        }

        return bestAngle
    }

    private func isAirbornePlaneAboveOrAhead(me: CombatPlaneState, in state: CombatState, maxDist: Double) -> Bool {
        for other in state.planes where other.playerID != me.playerID && other.isAlive {
            guard other.phase == .flying || other.phase == .recovery else { continue }
            let rel = computeWrappedVector(from: me.flight.position, to: other.flight.position)
            if hypot(rel.dx, rel.dy) < maxDist {
                return true
            }
        }
        return false
    }

    private func decideLegacyInput(
        me: CombatPlaneState,
        state: CombatState,
        teamPlay: Bool,
        difficulty: BotDifficulty,
        tick: Int,
        brain: inout BotBrain
    ) -> CombatInput {
        guard let target = selectTarget(for: me, in: state, teamPlay: teamPlay, brain: &brain) else {
            return CombatInput(flight: FlightInput(turn: 0, thrusting: true))
        }
        if brain.reactionCooldown > 0 {
            brain.reactionCooldown -= 1
            return CombatInput(flight: FlightInput(turn: brain.heldTurn, thrusting: true))
        }
        brain.reactionCooldown = brain.randomInt(difficulty.reactionRange.0, difficulty.reactionRange.1)
        let vec = computeWrappedVector(from: me.flight.position, to: target.flight.position)
        let dist = hypot(vec.dx, vec.dy)
        let desiredAngle = atan2(vec.dy, vec.dx)
        let err = wrapAngle(desiredAngle - me.flight.angle)
        let turn: Double
        if abs(err) <= (brain.heldTurn == 0 ? 0.35 : 0.18) {
            turn = 0
        } else {
            turn = err > 0 ? 1 : -1
        }
        brain.heldTurn = turn
        let fire = dist < 700 && abs(err) < 0.24 && (tick + me.playerID * 5) % 16 < 5
        return CombatInput(flight: FlightInput(turn: turn, thrusting: true, firePressed: fire), fire: fire)
    }

    private func selectTarget(
        for me: CombatPlaneState,
        in state: CombatState,
        teamPlay: Bool,
        brain: inout BotBrain
    ) -> CombatPlaneState? {
        let myTeam = CombatModel.teamID(for: me.playerID)
        let enemies = state.planes.filter { other in
            guard other.playerID != me.playerID, other.isAlive else { return false }
            if teamPlay && CombatModel.teamID(for: other.playerID) == myTeam {
                return false
            }
            return true
        }
        guard !enemies.isEmpty else { return nil }

        let airborne = enemies.filter { $0.phase == .flying || $0.phase == .recovery }
        let pool = airborne.isEmpty ? enemies : airborne

        // Stick with the pursued target if still alive in pool.
        if case .pursue(let preferredID?, _) = brain.maneuver,
           let sticky = pool.first(where: { $0.playerID == preferredID }) {
            return sticky
        }

        let sorted = pool.sorted { lhs, rhs in
            let lv = computeWrappedVector(from: me.flight.position, to: lhs.flight.position)
            let rv = computeWrappedVector(from: me.flight.position, to: rhs.flight.position)
            return hypot(lv.dx, lv.dy) < hypot(rv.dx, rv.dy)
        }

        // 75% nearest enemy, 25% alternate enemy for organic switching.
        if sorted.count > 1 && brain.randomDouble(0, 1) < 0.25 {
            return sorted[1]
        }
        return sorted.first
    }

    private func isTeammateInCone(
        me: CombatPlaneState,
        in state: CombatState,
        maxDist: Double,
        maxAngle: Double
    ) -> Bool {
        let myTeam = CombatModel.teamID(for: me.playerID)
        for other in state.planes where other.playerID != me.playerID && other.isAlive {
            guard CombatModel.teamID(for: other.playerID) == myTeam else { continue }
            let vec = computeWrappedVector(from: me.flight.position, to: other.flight.position)
            let allyDist = hypot(vec.dx, vec.dy)
            if allyDist < maxDist && abs(wrapAngle(atan2(vec.dy, vec.dx) - me.flight.angle)) < maxAngle {
                return true
            }
        }
        return false
    }

    private func selectBalloonTarget(
        for me: CombatPlaneState,
        in state: CombatState
    ) -> CombatBalloon? {
        let alive = state.balloons.filter(\.isAlive)
        guard !alive.isEmpty else { return nil }
        return alive.min { lhs, rhs in
            let lv = computeWrappedVector(from: me.flight.position, to: lhs.position)
            let rv = computeWrappedVector(from: me.flight.position, to: rhs.position)
            let lScore = hypot(lv.dx, lv.dy) * (lhs.isZeppelin ? 0.72 : 1.0)
            let rScore = hypot(rv.dx, rv.dy) * (rhs.isZeppelin ? 0.72 : 1.0)
            return lScore < rScore
        }
    }

    private func isNearGroundOrHangar(pos: Vector2, angle: Double) -> Bool {
        if pos.y < 170 { return true }
        if pos.y < 260 && sin(angle) < 0.2 { return true }
        if pos.y < 330 && sin(angle) < -0.15 { return true }
        if pos.y < 290 && sin(angle) < 0.25 {
            let nearHangar = Self.hangarBands.contains { band in
                pos.x >= band.minX - 150 && pos.x <= band.maxX + 150
            }
            if nearHangar { return true }
        }
        return false
    }

    private func computeWrappedVector(from origin: Vector2, to destination: Vector2) -> (dx: Double, dy: Double) {
        var dx = destination.x - origin.x
        if dx > Self.halfArenaWidth {
            dx -= Self.arenaWidth
        } else if dx < -Self.halfArenaWidth {
            dx += Self.arenaWidth
        }
        return (dx, destination.y - origin.y)
    }

    private func wrapAngle(_ angle: Double) -> Double {
        var wrapped = angle
        while wrapped <= -.pi { wrapped += .pi * 2.0 }
        while wrapped > .pi { wrapped -= .pi * 2.0 }
        return wrapped
    }
}
