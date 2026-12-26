import AVFoundation
import AppKit
import CoreGraphics
import CoreMedia
import CoreVideo
import DogfightPhysics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// CLI argument parser
var audioDir = "PhysicsPrototype/Sources/DogfightMacShell/Resources/Audio"
var mp4Out = "dist/DogfightArena-Trailer-1080p60.mp4"
var gifOut = "dist/DogfightArena-Cover-Animated.gif"
var previewDir: String? = nil

var i = 1
while i < CommandLine.arguments.count {
    switch CommandLine.arguments[i] {
    case "--audio-dir": if i + 1 < CommandLine.arguments.count { audioDir = CommandLine.arguments[i + 1]; i += 1 }
    case "--mp4-out": if i + 1 < CommandLine.arguments.count { mp4Out = CommandLine.arguments[i + 1]; i += 1 }
    case "--gif-out": if i + 1 < CommandLine.arguments.count { gifOut = CommandLine.arguments[i + 1]; i += 1 }
    case "--preview-dir": if i + 1 < CommandLine.arguments.count { previewDir = CommandLine.arguments[i + 1]; i += 1 }
    default: break
    }
    i += 1
}

struct SceneSpec {
    let duration: Double
    let theme: TrailerSkyTheme
    let map: ArenaMap
    let teamPlay: Bool
    let balloonsEnabled: Bool
    let windEnabled: Bool
    let prewarmTicks: Int
    let seed: UInt64
    let diffs: [BotDifficulty]
    let headline: String
    let sub: String
    let scheduleLightning: Bool
    let isEndCard: Bool
}

let scenes: [SceneSpec] = [
    SceneSpec(
        duration: 4.2, theme: .classicCobalt, map: .airfield,
        teamPlay: false, balloonsEnabled: false, windEnabled: false,
        prewarmTicks: 0, seed: 0x19940001,
        diffs: [.ace, .normal, .normal, .easy],
        headline: "", sub: "", scheduleLightning: false, isEndCard: false
    ),
    SceneSpec(
        duration: 6.8, theme: .classicCobalt, map: .airfield,
        teamPlay: false, balloonsEnabled: false, windEnabled: false,
        prewarmTicks: 185, seed: 0x20260002,
        diffs: [.ace, .normal, .ace, .easy],
        headline: "AUTHENTIC 50 HZ FLIGHT PHYSICS",
        sub: "STALLS  ·  DIVE RECOVERY  ·  1–4 PLAYERS",
        scheduleLightning: false, isEndCard: false
    ),
    SceneSpec(
        duration: 7.0, theme: .sunsetAce, map: .canyon,
        teamPlay: false, balloonsEnabled: true, windEnabled: false,
        prewarmTicks: 420, seed: 0x20260003,
        diffs: [.ace, .normal, .normal, .easy],
        headline: "BARRAGE BALLOONS & ARMORED ZEPPELINS",
        sub: "DODGE OR POP  ·  +1 LIFE EVERY 5 PTS",
        scheduleLightning: false, isEndCard: false
    ),
    SceneSpec(
        duration: 7.0, theme: .nightPatrol, map: .carrier,
        teamPlay: true, balloonsEnabled: false, windEnabled: true,
        prewarmTicks: 210, seed: 0x20260004,
        diffs: [.ace, .ace, .normal, .normal],
        headline: "3 SYMMETRIC MAPS  ·  2V2 TEAMS",
        sub: "DYNAMIC CROSSWIND  ·  4 COPPER SKIES",
        scheduleLightning: false, isEndCard: false
    ),
    SceneSpec(
        duration: 5.0, theme: .stormFront, map: .airfield,
        teamPlay: false, balloonsEnabled: true, windEnabled: true,
        prewarmTicks: 260, seed: 0x20260005,
        diffs: [.ace, .normal, .normal, .easy],
        headline: "SMART AI ACES  ·  EASY / NORMAL / ACE",
        sub: "KEYBOARD & UP TO 4 GAMEPADS",
        scheduleLightning: true, isEndCard: false
    ),
    SceneSpec(
        duration: 6.0, theme: .classicCobalt, map: .airfield,
        teamPlay: false, balloonsEnabled: false, windEnabled: false,
        prewarmTicks: 0, seed: 0x20260006,
        diffs: [.normal, .normal, .normal, .normal],
        headline: "", sub: "", scheduleLightning: false, isEndCard: true
    ),
]

let fps = 60
let fixedStep = 1.0 / 50.0
let totalDuration = scenes.reduce(0.0) { $0 + $1.duration }
let totalFrames = Int((totalDuration * Double(fps)).rounded())

func makeMatch(for spec: SceneSpec) -> (MatchModel, MatchState, BotPilot) {
    var cConfig = CombatConfig()
    cConfig.arenaMap = spec.map
    cConfig.teamPlay = spec.teamPlay
    cConfig.balloonsEnabled = spec.balloonsEnabled
    cConfig.isDynamicWindEnabled = spec.windEnabled
    cConfig.startingLives = 10

    var mConfig = MatchConfig()
    mConfig.victoryMode = .livesElimination
    mConfig.arenaMap = spec.map
    mConfig.teamPlay = spec.teamPlay
    mConfig.balloonsEnabled = spec.balloonsEnabled
    mConfig.minPlayersToStart = 2

    let model = MatchModel(combatModel: CombatModel(config: cConfig, seed: spec.seed), config: mConfig)
    let seats = (0..<4).map { MatchSeat(playerID: $0, displayName: "P\($0 + 1)", isActive: true, isReady: true) }
    let planes = (0..<4).map { id -> CombatPlaneState in
        let orig = FlightModelOriginal.runwayState(playerID: id, livesRemaining: 10)
        return CombatPlaneState(playerID: id, flight: FlightState(), originalFlight: orig, phase: .runway, isAlive: true, livesRemaining: 10)
    }
    var state = MatchState(seats: seats, combat: CombatState(planes: planes))
    let bot = BotPilot(seed: spec.seed)

    // Trigger immediate start
    var mm = model
    let r = mm.step(state: state, inputs: [:], deltaTime: 0)
    state = r.state
    return (mm, state, bot)
}

func makeClouds() -> [TrailerCloud] {
    [
        TrailerCloud(x: 0.12, y: 0.34, speed: 0.0028, w: 0.130, h: 0.072),
        TrailerCloud(x: 0.39, y: 0.39, speed: 0.0036, w: 0.150, h: 0.084),
        TrailerCloud(x: 0.65, y: 0.31, speed: 0.0023, w: 0.120, h: 0.068),
        TrailerCloud(x: 0.86, y: 0.45, speed: 0.0045, w: 0.140, h: 0.078),
        TrailerCloud(x: 0.50, y: 0.49, speed: 0.0031, w: 0.110, h: 0.064),
    ]
}

// Pass 1: Simulate all scenes & record snapshots + stereo audio
print("Simulating \(totalFrames) frames (\(totalDuration)s @ \(fps)fps)...")
let mixer = TrailerAudioMixer(duration: totalDuration, audioDir: audioDir)
var frames: [FrameSnapshot] = []
frames.reserveCapacity(totalFrames)

var globalTime = 0.0
var partRng: UInt64 = 0x123456789ABCDEF
@MainActor
func prand(_ lo: Double, _ hi: Double) -> Double {
    partRng = partRng &* 6364136223846793005 &+ 1
    let u = Double(partRng >> 11) / Double(1 << 53)
    return lo + (hi - lo) * u
}

for (sceneIdx, spec) in scenes.enumerated() {
    var (model, state, bot) = makeMatch(for: spec)
    var clouds = makeClouds()
    var particles: [TrailerParticle] = []
    var callouts: [TrailerCallout] = []
    var simTick = 0
    var simAcc = 0.0
    var pulsePhase = 0.0
    var sockPhase = 0.0
    var shakeIntensity = 0.0
    var prevPlanes: [CombatPlaneState] = state.combat.planes

    func addExplosion(_ x: Double, _ y: Double, _ color: UInt32, heavy: Bool) {
        shakeIntensity = max(shakeIntensity, heavy ? 8.0 : 4.5)
        let n = heavy ? 24 : 15
        for i in 0..<n {
            let ang = prand(0, .pi * 2)
            let spd = prand(40, heavy ? 250 : 180)
            let smoke = (i % 3 == 0)
            if particles.count >= 240 { particles.removeFirst() }
            particles.append(TrailerParticle(
                x: x, y: y, vx: cos(ang) * spd, vy: sin(ang) * spd + (smoke ? 26 : 42),
                age: 0, life: smoke ? prand(0.65, 1.1) : prand(0.4, 0.85),
                size: smoke ? prand(10, 17) : prand(4, 7),
                color: smoke ? 0x2e2929 : ((i % 2 == 0) ? color : 0xffc738),
                isDebris: !smoke
            ))
        }
    }

    // Pre-warm physics for action shots
    if !spec.isEndCard && spec.prewarmTicks > 0 {
        for _ in 0..<spec.prewarmTicks {
            simTick += 1
            var inputs: [Int: CombatInput] = [:]
            for p in 0..<4 {
                inputs[p] = bot.decideInput(for: p, state: state.combat, teamPlay: spec.teamPlay, difficulty: spec.diffs[p], tick: simTick)
            }
            let r = model.step(state: state, inputs: inputs, deltaTime: fixedStep)
            state = r.state
            if state.phase == .finished {
                let fresh = makeMatch(for: spec)
                model = fresh.0; state = fresh.1; bot = fresh.2
            }
        }
        // Guarantee a crisp visible Armored Zeppelin in Scene 3
        if spec.balloonsEnabled && sceneIdx == 2 && !state.combat.balloons.contains(where: { $0.isZeppelin && $0.isAlive }) {
            state.combat.balloons.append(CombatBalloon(
                id: 900, position: Vector2(x: 960, y: 740), velocity: Vector2(x: 34, y: 0),
                radius: 46, hp: 2, maxHP: 3, points: 3, isZeppelin: true, isAlive: true
            ))
        }
        prevPlanes = state.combat.planes
    }

    let sceneFrames = Int((spec.duration * Double(fps)).rounded())
    let dtFrame = 1.0 / Double(fps)

    // Title slam cue & end-card fanfare
    if sceneIdx == 0 {
        mixer.stamp("dfx_launch", atTime: 0.4, pan: -0.35, gain: 0.45)
        mixer.stamp("dfx_cue", atTime: 0.90, pan: 0.0, gain: 0.34, rate: 1.08)
    }
    if spec.isEndCard {
        mixer.stamp("dfx_cue", atTime: globalTime + 0.12, pan: 0.0, gain: 0.56)
    }

    for f in 0..<sceneFrames {
        let sceneTime = Double(f) * dtFrame
        let tNow = globalTime + sceneTime
        pulsePhase += dtFrame

        let windNorm: Double = spec.windEnabled
            ? max(-1.0, min(1.0, Double(state.combat.currentWindFixedPerTick) / 110.0))
            : -0.25
        sockPhase += dtFrame * (1.6 + abs(windNorm) * 9.0 + (spec.theme.id == "STORM_FRONT" ? 2.5 : 0.0))
        let baseDir = spec.windEnabled ? windNorm * 3.8 : -1.0
        for ci in clouds.indices {
            clouds[ci].x += clouds[ci].speed * baseDir * dtFrame
            if clouds[ci].x < -0.15 { clouds[ci].x += 1.3 }
            if clouds[ci].x > 1.15 { clouds[ci].x -= 1.3 }
        }

        if shakeIntensity > 0.1 { shakeIntensity *= pow(0.015, dtFrame) } else { shakeIntensity = 0 }
        let shakeX = shakeIntensity > 0.1 ? prand(-shakeIntensity, shakeIntensity) : 0
        let shakeY = shakeIntensity > 0.1 ? prand(-shakeIntensity, shakeIntensity) : 0

        // Storm lightning pulses in Scene 5
        var lightningAlpha = 0.0
        if spec.scheduleLightning {
            if (sceneTime > 1.1 && sceneTime < 1.38) || (sceneTime > 3.1 && sceneTime < 3.42) {
                lightningAlpha = 0.65
            }
        }

        // Update particles & callouts
        for pi in particles.indices.reversed() {
            particles[pi].age += dtFrame
            if particles[pi].age >= particles[pi].life { particles.remove(at: pi); continue }
            particles[pi].x += particles[pi].vx * dtFrame
            particles[pi].y += particles[pi].vy * dtFrame
            if particles[pi].isDebris { particles[pi].vy -= 260 * dtFrame }
            else { particles[pi].vx *= 0.96; particles[pi].vy *= 0.96; particles[pi].size += 12 * dtFrame }
        }
        for ci in callouts.indices.reversed() {
            callouts[ci].age += dtFrame
            if callouts[ci].age >= callouts[ci].life { callouts.remove(at: ci); continue }
            callouts[ci].y += 42 * dtFrame
        }

        if !spec.isEndCard {
            simAcc += dtFrame
            while simAcc >= fixedStep {
                simTick += 1
                prevPlanes = state.combat.planes
                var inputs: [Int: CombatInput] = [:]
                for p in 0..<4 {
                    inputs[p] = bot.decideInput(for: p, state: state.combat, teamPlay: spec.teamPlay, difficulty: spec.diffs[p], tick: simTick)
                }
                let r = model.step(state: state, inputs: inputs, deltaTime: fixedStep)
                state = r.state
                if r.bulletsFired > 0 {
                    if let b = state.combat.bullets.last {
                        mixer.stamp("dfx_shot", atTime: tNow, pan: TrailerAudioMixer.panForArenaX(b.position.x), gain: 0.34)
                    }
                }
                if !r.hits.isEmpty {
                    let tgt = r.hits[0].targetID
                    let pos = state.combat.planes[tgt].position
                    mixer.stamp(r.hits.count >= 2 ? "dfx_midair_crunch" : "dfx_crash", atTime: tNow, pan: TrailerAudioMixer.panForArenaX(pos.x), gain: 0.52)
                }
                for p in state.combat.planes {
                    let prev = prevPlanes[p.playerID]
                    let pan = TrailerAudioMixer.panForArenaX(p.position.x)
                    if prev.originalFlight?.mode == .prelaunch && p.originalFlight?.mode == .runway {
                        mixer.stamp("dfx_launch", atTime: tNow, pan: pan, gain: 0.36)
                    }
                    if prev.phase != .recovery && p.phase == .recovery {
                        mixer.stamp("dfx_recovery", atTime: tNow, pan: pan, gain: 0.36)
                    }
                    if prev.phase == .recovery && p.phase == .flying {
                        mixer.stamp("dfx_engine_restart", atTime: tNow, pan: pan, gain: 0.36)
                    }
                    if prev.phase != .dead && p.phase == .dead {
                        addExplosion(p.position.x, p.position.y, TrailerRenderer.playerPrimary[p.playerID], heavy: r.hits.count >= 2)
                        if r.hits.isEmpty {
                            mixer.stamp("dfx_crash", atTime: tNow, pan: pan, gain: 0.44)
                        }
                    }
                    if p.isAlive && p.originalFlight?.mode == .flight && (p.originalFlight?.speed ?? 0) > 0x0260 && simTick % 2 == 0 {
                        if particles.count >= 240 { particles.removeFirst() }
                        particles.append(TrailerParticle(
                            x: p.position.x - cos(p.angle) * 18, y: p.position.y - sin(p.angle) * 18,
                            vx: prand(-8, 8), vy: prand(-8, 8), age: 0, life: 0.36, size: 4, color: 0xffffff, isDebris: false
                        ))
                    }
                }
                for pop in r.balloonPops {
                    addExplosion(pop.position.x, pop.position.y, pop.isZeppelin ? 0xd9e0f0 : 0xeb472e, heavy: pop.isZeppelin)
                    mixer.stamp(pop.isZeppelin ? "dfx_midair_crunch" : "dfx_crash", atTime: tNow, pan: TrailerAudioMixer.panForArenaX(pop.position.x), gain: 0.48)
                    if pop.shooterID != nil && pop.points > 0 {
                        callouts.append(TrailerCallout(
                            x: pop.position.x, y: pop.position.y + 18, age: 0, life: 1.25,
                            text: pop.isZeppelin ? "+\(pop.points) ZEP" : "+\(pop.points)",
                            color: pop.isZeppelin ? 0xffe04c : 0xffffff
                        ))
                    }
                }
                for hp in r.balloonArmorHits {
                    mixer.stamp("dfx_hangar_clang", atTime: tNow, pan: TrailerAudioMixer.panForArenaX(hp.x), gain: 0.44)
                }
                for pid in r.extraLivesAwarded {
                    let p = state.combat.planes[pid]
                    callouts.append(TrailerCallout(x: p.position.x, y: p.position.y + 24, age: 0, life: 1.35, text: "+1 LIFE!", color: 0x75ff59))
                    mixer.stamp("dfx_engine_restart", atTime: tNow, pan: TrailerAudioMixer.panForArenaX(p.position.x), gain: 0.5)
                }
                if state.phase == .finished {
                    let fresh = makeMatch(for: spec)
                    model = fresh.0; state = fresh.1; bot = fresh.2
                    prevPlanes = state.combat.planes
                }
                simAcc -= fixedStep
            }

            // Stamp soft engine hums for this frame slice
            let running = state.combat.planes.filter { $0.isAlive && ($0.originalFlight?.mode == .runway || $0.originalFlight?.mode == .flight) }
            let egain: Float = running.isEmpty ? 0 : Float(0.065 / sqrt(Double(running.count)))
            let detune = [0.97, 1.0, 1.03, 1.06]
            for p in running {
                let spd = Double(p.originalFlight?.speed ?? 0x0180)
                let period = max(200.0, Double(0x27c) - spd * 0.5)
                let rate = max(0.75, min(2.0, (Double(0x27c) / period) * detune[p.playerID % 4]))
                mixer.stampEngineSlice("dfx_engine_\(p.playerID % 4)", t0: tNow, t1: tNow + dtFrame,
                                       pan: TrailerAudioMixer.panForArenaX(p.position.x), gain: egain, rate: rate)
            }
        }

        // Smooth fade transitions at scene edges
        var fadeAlpha = 0.0
        if sceneIdx > 0 && sceneTime < 0.22 { fadeAlpha = max(fadeAlpha, 1.0 - sceneTime / 0.22) }
        if sceneIdx < scenes.count - 1 && sceneTime > spec.duration - 0.22 {
            fadeAlpha = max(fadeAlpha, (sceneTime - (spec.duration - 0.22)) / 0.22)
        }
        if sceneIdx == scenes.count - 1 && sceneTime > spec.duration - 0.6 {
            fadeAlpha = max(fadeAlpha, (sceneTime - (spec.duration - 0.6)) / 0.6)
        }

        let alpha = max(0.0, min(1.0, simAcc / fixedStep))
        var planeSnaps: [PlaneSnapshot] = []
        if spec.isEndCard {
            // Decorative patrolling biplanes behind end card
            let px0 = ((pulsePhase * 190.0).truncatingRemainder(dividingBy: 2240.0)) - 160.0
            let px1 = 2080.0 - ((pulsePhase * 170.0 + 400.0).truncatingRemainder(dividingBy: 2240.0))
            planeSnaps = [
                PlaneSnapshot(playerID: 0, x: px0, y: 740 + sin(pulsePhase * 1.4) * 32, angle: 0.05, isAlive: true, engineRunning: true, explodingCounter: 0, explodingHeading: 0, lives: 10, balloonPoints: 0, isExploding: false),
                PlaneSnapshot(playerID: 1, x: px1, y: 260 + cos(pulsePhase * 1.6) * 24, angle: .pi - 0.05, isAlive: true, engineRunning: true, explodingCounter: 0, explodingHeading: 0, lives: 10, balloonPoints: 0, isExploding: false),
            ]
        } else {
            for p in state.combat.planes {
                let prev = prevPlanes[p.playerID]
                var rx = p.position.x, ry = p.position.y, ra = p.angle
                if p.isAlive && prev.isAlive && (prev.phase == p.phase || (prev.phase != .runway && p.phase != .runway)) {
                    var dx = p.position.x - prev.position.x
                    if dx > 960 { dx -= 1920 } else if dx < -960 { dx += 1920 }
                    rx = prev.position.x + dx * alpha
                    if rx < 0 { rx += 1920 } else if rx > 1920 { rx -= 1920 }
                    ry = prev.position.y + (p.position.y - prev.position.y) * alpha
                    var da = p.angle - prev.angle
                    while da <= -.pi { da += .pi * 2 }
                    while da > .pi { da -= .pi * 2 }
                    if abs(da) <= 0.65 { ra = prev.angle + da * alpha }
                }
                let orig = p.originalFlight
                planeSnaps.append(PlaneSnapshot(
                    playerID: p.playerID, x: rx, y: ry, angle: ra, isAlive: p.isAlive,
                    engineRunning: orig?.mode == .runway || orig?.mode == .flight,
                    explodingCounter: orig?.counter ?? 0, explodingHeading: Int(orig?.heading ?? 0),
                    lives: p.livesRemaining, balloonPoints: p.balloonPoints,
                    isExploding: orig?.mode == .exploding
                ))
            }
        }

        let bulletSnaps = state.combat.bullets.map { b -> BulletSnapshot in
            let back = b.age >= fixedStep ? (1.0 - alpha) * fixedStep : 0
            return BulletSnapshot(x: b.position.x - b.velocity.x * back, y: b.position.y - b.velocity.y * back, vx: b.velocity.x, vy: b.velocity.y)
        }
        let balSnaps = state.combat.balloons.filter(\.isAlive).map { b in
            BalloonSnapshot(id: b.id, x: b.position.x - b.velocity.x * ((1.0 - alpha) * fixedStep), y: b.position.y, vx: b.velocity.x, hp: b.hp, maxHP: b.maxHP, isZeppelin: b.isZeppelin)
        }

        frames.append(FrameSnapshot(
            theme: spec.theme, map: spec.map, teamPlay: spec.teamPlay,
            balloonsEnabled: spec.balloonsEnabled, windEnabled: spec.windEnabled,
            windNorm: windNorm, socksPhase: sockPhase, pulsePhase: pulsePhase,
            lightningAlpha: lightningAlpha, shakeX: shakeX, shakeY: shakeY,
            planes: planeSnaps, bullets: bulletSnaps, balloons: balSnaps,
            clouds: clouds, particles: particles, callouts: callouts,
            botTags: spec.diffs.map(\.shortTag),
            globalTime: tNow, sceneTime: sceneTime, sceneDuration: spec.duration,
            sceneIndex: sceneIdx, titleHeadline: spec.headline, titleSub: spec.sub,
            fadeAlpha: fadeAlpha
        ))
    }
    globalTime += spec.duration
}

print("Mixing retro arcade bed + stereo SFX...")
mixer.renderRetroBed(duration: totalDuration, fadeOutStart: 29.2)
let pcm = mixer.exportInterleavedInt16()

// Pass 2: Encode video-only H.264 MP4 + audio-only AAC M4A, then mux losslessly.
// Separate writers eliminate AVAssetWriter audio/video interleave deadlocks completely.
let mp4URL = URL(fileURLWithPath: mp4Out)
let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("dogfight_trailer_\(UUID().uuidString)")
try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempDir) }

let tempVideoURL = tempDir.appendingPathComponent("video.mp4")
let tempAudioURL = tempDir.appendingPathComponent("audio.m4a")
try FileManager.default.createDirectory(at: mp4URL.deletingLastPathComponent(), withIntermediateDirectories: true)
try? FileManager.default.removeItem(at: mp4URL)

let colorSpace = CGColorSpaceCreateDeviceRGB()
let bgraInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)

// 2a. Video-only H.264 MP4
let videoWriter = try AVAssetWriter(outputURL: tempVideoURL, fileType: .mp4)
let videoSettings: [String: Any] = [
    AVVideoCodecKey: AVVideoCodecType.h264,
    AVVideoWidthKey: 1920,
    AVVideoHeightKey: 1080,
    AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 12_000_000,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        AVVideoMaxKeyFrameIntervalKey: 60,
    ],
]
let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
videoInput.expectsMediaDataInRealTime = false
let pixelAttrs: [String: Any] = [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    kCVPixelBufferWidthKey as String: 1920,
    kCVPixelBufferHeightKey as String: 1080,
]
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: pixelAttrs)
videoWriter.add(videoInput)
videoWriter.startWriting()
videoWriter.startSession(atSourceTime: .zero)

print("Encoding video track (\(frames.count) frames, 1920x1080 @ 60fps)...")
fflush(stdout)
var videoCursor = 0
while videoCursor < frames.count && videoWriter.status == .writing {
    if !videoInput.isReadyForMoreMediaData {
        Thread.sleep(forTimeInterval: 0.002)
        continue
    }
    autoreleasepool {
        var pbOpt: CVPixelBuffer?
        if let pool = adaptor.pixelBufferPool {
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pbOpt)
        }
        if let pb = pbOpt {
            CVPixelBufferLockBaseAddress(pb, [])
            if let ctx = CGContext(
                data: CVPixelBufferGetBaseAddress(pb),
                width: 1920,
                height: 1080,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                space: colorSpace,
                bitmapInfo: bgraInfo.rawValue
            ) {
                TrailerRenderer.renderFrame(ctx, snap: frames[videoCursor], width: 1920, height: 1080)
            }
            CVPixelBufferUnlockBaseAddress(pb, [])
            let pts = CMTime(value: Int64(videoCursor), timescale: Int32(fps))
            if !adaptor.append(pb, withPresentationTime: pts) {
                fputs("adaptor.append failed: \(videoWriter.error?.localizedDescription ?? "unknown")\n", stderr)
            }
        }
    }
    videoCursor += 1
    if videoCursor % 360 == 0 || videoCursor == frames.count {
        print("  Video progress: \(videoCursor)/\(frames.count) frames")
        fflush(stdout)
    }
}
videoInput.markAsFinished()
let vSem = DispatchSemaphore(value: 0)
videoWriter.finishWriting { vSem.signal() }
vSem.wait()
if videoWriter.status != .completed {
    fputs("videoWriter failed: \(videoWriter.error?.localizedDescription ?? "unknown")\n", stderr)
    exit(1)
}

// 2b. Audio-only Stereo AAC M4A
print("Encoding stereo AAC audio track...")
fflush(stdout)
let audioWriter = try AVAssetWriter(outputURL: tempAudioURL, fileType: .m4a)
let audioSettings: [String: Any] = [
    AVFormatIDKey: kAudioFormatMPEG4AAC,
    AVSampleRateKey: TrailerAudioMixer.sampleRate,
    AVNumberOfChannelsKey: 2,
    AVEncoderBitRateKey: 192_000,
]
let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
audioInput.expectsMediaDataInRealTime = false
audioWriter.add(audioInput)

var asbd = AudioStreamBasicDescription(
    mSampleRate: TrailerAudioMixer.sampleRate,
    mFormatID: kAudioFormatLinearPCM,
    mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
    mBytesPerPacket: 4,
    mFramesPerPacket: 1,
    mBytesPerFrame: 4,
    mChannelsPerFrame: 2,
    mBitsPerChannel: 16,
    mReserved: 0
)
var audioFormatDesc: CMAudioFormatDescription?
CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &audioFormatDesc)

@MainActor
func makeAudioSampleBuffer(startFrame: Int, frameCount: Int) -> CMSampleBuffer? {
    guard let fmt = audioFormatDesc, frameCount > 0 else { return nil }
    let byteCount = frameCount * 4
    var blockBuffer: CMBlockBuffer?
    var status = CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: byteCount, blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0, dataLength: byteCount, flags: 0, blockBufferOut: &blockBuffer)
    guard status == noErr, let bb = blockBuffer else { return nil }
    status = CMBlockBufferAssureBlockMemory(bb)
    guard status == noErr else { return nil }
    let copyStatus = pcm.withUnsafeBufferPointer { ptr -> OSStatus in
        guard let base = ptr.baseAddress else { return -1 }
        return CMBlockBufferReplaceDataBytes(with: base.advanced(by: startFrame * 2), blockBuffer: bb, offsetIntoDestination: 0, dataLength: byteCount)
    }
    guard copyStatus == noErr else { return nil }
    var sbuf: CMSampleBuffer?
    let pts = CMTime(value: Int64(startFrame), timescale: Int32(TrailerAudioMixer.sampleRateInt))
    var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: Int32(TrailerAudioMixer.sampleRateInt)), presentationTimeStamp: pts, decodeTimeStamp: .invalid)
    var sampleSize: Int = 4
    status = CMSampleBufferCreateReady(allocator: kCFAllocatorDefault, dataBuffer: bb, formatDescription: fmt, sampleCount: frameCount, sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &sampleSize, sampleBufferOut: &sbuf)
    return status == noErr ? sbuf : nil
}

audioWriter.startWriting()
audioWriter.startSession(atSourceTime: .zero)
var audioCursor = 0
let totalAudioFrames = pcm.count / 2
let audioChunkFrames = 4096
while audioCursor < totalAudioFrames && audioWriter.status == .writing {
    if !audioInput.isReadyForMoreMediaData {
        Thread.sleep(forTimeInterval: 0.002)
        continue
    }
    let count = min(audioChunkFrames, totalAudioFrames - audioCursor)
    autoreleasepool {
        if let sbuf = makeAudioSampleBuffer(startFrame: audioCursor, frameCount: count) {
            if !audioInput.append(sbuf) {
                fputs("audioInput.append failed: \(audioWriter.error?.localizedDescription ?? "unknown")\n", stderr)
            }
        }
    }
    audioCursor += count
}
audioInput.markAsFinished()
let aSem = DispatchSemaphore(value: 0)
audioWriter.finishWriting { aSem.signal() }
aSem.wait()
if audioWriter.status != .completed {
    fputs("audioWriter failed: \(audioWriter.error?.localizedDescription ?? "unknown")\n", stderr)
    exit(1)
}

// 2c. Mux H.264 + AAC losslessly into final MP4
print("Muxing video + stereo AAC into \(mp4Out)...")
fflush(stdout)
let composition = AVMutableComposition()
let vAsset = AVURLAsset(url: tempVideoURL)
let aAsset = AVURLAsset(url: tempAudioURL)

final class TrackBox: @unchecked Sendable {
    var vTrack: AVAssetTrack?
    var aTrack: AVAssetTrack?
    var duration: CMTime = .zero
}
let tBox = TrackBox()
tBox.duration = CMTime(value: Int64(frames.count), timescale: Int32(fps))
let tSem = DispatchSemaphore(value: 0)
Task.detached {
    tBox.vTrack = try? await vAsset.loadTracks(withMediaType: .video).first
    tBox.aTrack = try? await aAsset.loadTracks(withMediaType: .audio).first
    if let d = try? await vAsset.load(.duration) { tBox.duration = d }
    tSem.signal()
}
tSem.wait()

if let vt = tBox.vTrack, let compV = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
    try compV.insertTimeRange(CMTimeRange(start: .zero, duration: tBox.duration), of: vt, at: .zero)
}
if let at = tBox.aTrack, let compA = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
    try compA.insertTimeRange(CMTimeRange(start: .zero, duration: tBox.duration), of: at, at: .zero)
}

guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
    fputs("Failed to create AVAssetExportSession\n", stderr)
    exit(1)
}
exporter.outputURL = mp4URL
exporter.outputFileType = .mp4
exporter.shouldOptimizeForNetworkUse = true

let eSem = DispatchSemaphore(value: 0)
exporter.exportAsynchronously { eSem.signal() }
eSem.wait()
if exporter.status != .completed {
    fputs("AVAssetExportSession failed: \(exporter.error?.localizedDescription ?? "unknown")\n", stderr)
    exit(1)
}
let mp4Size = (try? FileManager.default.attributesOfItem(atPath: mp4Out)[.size] as? Int) ?? 0
print("DONE MP4: \(mp4Out) (\(mp4Size / 1024) KB, \(frames.count) frames, \(String(format: "%.1f", totalDuration))s, tracks: v=\(tBox.vTrack != nil) a=\(tBox.aTrack != nil))")

// Optional verification stills directly from encoded MP4
if let pDir = previewDir {
    try FileManager.default.createDirectory(atPath: pDir, withIntermediateDirectories: true)
    let asset = AVURLAsset(url: mp4URL)
    let gen = AVAssetImageGenerator(asset: asset)
    gen.appliesPreferredTrackTransform = true
    gen.requestedTimeToleranceBefore = .zero
    gen.requestedTimeToleranceAfter = .zero
    for (idx, sec) in [2.5, 7.5, 14.5, 21.5, 26.25, 33.5].enumerated() {
        let t = CMTime(seconds: sec, preferredTimescale: 600)
        if let cg = try? gen.copyCGImage(at: t, actualTime: nil) {
            let rep = NSBitmapImageRep(cgImage: cg)
            if let png = rep.representation(using: .png, properties: [:]) {
                let path = "\(pDir)/preview_\(idx)_\(Int(sec))s.png"
                try png.write(to: URL(fileURLWithPath: path))
                print("  Preview still: \(path)")
            }
        }
    }
}

// Pass 3: Animated itch.io Cover GIF (630x500, 12 fps, 4.5s = 54 frames)
print("Encoding animated itch.io cover GIF to \(gifOut)...")
let gifURL = URL(fileURLWithPath: gifOut)
try? FileManager.default.removeItem(at: gifURL)
let gifW = 630
let gifH = 500
let gifFPS = 12
let gifFrames = 54
let gifDelay = 1.0 / Double(gifFPS)

let gifSpec = SceneSpec(
    duration: Double(gifFrames) / Double(gifFPS),
    theme: .classicCobalt, map: .airfield, teamPlay: false, balloonsEnabled: true,
    windEnabled: false, prewarmTicks: 240, seed: 0x1994BEEF,
    diffs: [.ace, .normal, .normal, .easy], headline: "", sub: "",
    scheduleLightning: false, isEndCard: false
)
var (gModel, gState, gBot) = makeMatch(for: gifSpec)
var gClouds = makeClouds()
var gTick = 0
for _ in 0..<gifSpec.prewarmTicks {
    gTick += 1
    var inp: [Int: CombatInput] = [:]
    for p in 0..<4 { inp[p] = gBot.decideInput(for: p, state: gState.combat, teamPlay: false, difficulty: gifSpec.diffs[p], tick: gTick) }
    gState = gModel.step(state: gState, inputs: inp, deltaTime: fixedStep).state
    if gState.phase == .finished {
        let fresh = makeMatch(for: gifSpec); gModel = fresh.0; gState = fresh.1; gBot = fresh.2
    }
}

guard let dest = CGImageDestinationCreateWithURL(gifURL as CFURL, UTType.gif.identifier as CFString, gifFrames, nil) else {
    fputs("Failed to create GIF destination\n", stderr)
    exit(1)
}
let gifProps: [CFString: Any] = [
    kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
]
CGImageDestinationSetProperties(dest, gifProps as CFDictionary)

let rgbaInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
var gAcc = 0.0
var gPulse = 0.0
for gf in 0..<gifFrames {
    let dtG = gifDelay
    gPulse += dtG
    for ci in gClouds.indices {
        gClouds[ci].x -= gClouds[ci].speed * dtG
        if gClouds[ci].x < -0.15 { gClouds[ci].x += 1.3 }
    }
    gAcc += dtG
    while gAcc >= fixedStep {
        gTick += 1
        var inp: [Int: CombatInput] = [:]
        for p in 0..<4 { inp[p] = gBot.decideInput(for: p, state: gState.combat, teamPlay: false, difficulty: gifSpec.diffs[p], tick: gTick) }
        gState = gModel.step(state: gState, inputs: inp, deltaTime: fixedStep).state
        if gState.phase == .finished {
            let fresh = makeMatch(for: gifSpec); gModel = fresh.0; gState = fresh.1; gBot = fresh.2
        }
        gAcc -= fixedStep
    }
    guard let gCtx = CGContext(data: nil, width: gifW, height: gifH, bitsPerComponent: 8, bytesPerRow: gifW * 4, space: colorSpace, bitmapInfo: rgbaInfo.rawValue) else { continue }
    let pSnaps = gState.combat.planes.map { p in
        PlaneSnapshot(playerID: p.playerID, x: p.position.x, y: p.position.y, angle: p.angle, isAlive: p.isAlive, engineRunning: p.originalFlight?.mode == .flight || p.originalFlight?.mode == .runway, explodingCounter: p.originalFlight?.counter ?? 0, explodingHeading: Int(p.originalFlight?.heading ?? 0), lives: p.livesRemaining, balloonPoints: p.balloonPoints, isExploding: p.originalFlight?.mode == .exploding)
    }
    let bSnaps = gState.combat.bullets.map { BulletSnapshot(x: $0.position.x, y: $0.position.y, vx: $0.velocity.x, vy: $0.velocity.y) }
    let balSnaps = gState.combat.balloons.filter(\.isAlive).map { BalloonSnapshot(id: $0.id, x: $0.position.x, y: $0.position.y, vx: $0.velocity.x, hp: $0.hp, maxHP: $0.maxHP, isZeppelin: $0.isZeppelin) }
    let snap = FrameSnapshot(
        theme: .classicCobalt, map: .airfield, teamPlay: false, balloonsEnabled: true,
        windEnabled: false, windNorm: -0.25, socksPhase: gPulse * 3.0, pulsePhase: gPulse,
        lightningAlpha: 0, shakeX: 0, shakeY: 0, planes: pSnaps, bullets: bSnaps,
        balloons: balSnaps, clouds: gClouds, particles: [], callouts: [],
        botTags: ["", "", "", ""], globalTime: Double(gf) * gifDelay, sceneTime: 0,
        sceneDuration: 4.5, sceneIndex: 1, titleHeadline: "", titleSub: "", fadeAlpha: 0
    )
    TrailerRenderer.renderFrame(gCtx, snap: snap, width: CGFloat(gifW), height: CGFloat(gifH), coverMode: true)
    if let cg = gCtx.makeImage() {
        let fProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: gifDelay]
        ]
        CGImageDestinationAddImage(dest, cg, fProps as CFDictionary)
    }
}
guard CGImageDestinationFinalize(dest) else {
    fputs("Failed to finalize GIF\n", stderr)
    exit(1)
}
let gifSize = (try? FileManager.default.attributesOfItem(atPath: gifOut)[.size] as? Int) ?? 0
print("DONE GIF: \(gifOut) (\(gifSize / 1024) KB, \(gifFrames) frames, \(gifW)x\(gifH))")
