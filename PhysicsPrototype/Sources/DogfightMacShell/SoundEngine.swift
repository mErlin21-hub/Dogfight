import AVFoundation
import Foundation
import DogfightPhysics

enum ShellSoundEvent: String, CaseIterable {
    case engineLoop = "dfx_engine_loop"
    case engine0 = "dfx_engine_0"
    case engine1 = "dfx_engine_1"
    case engine2 = "dfx_engine_2"
    case engine3 = "dfx_engine_3"
    case shot = "dfx_shot"
    case launch = "dfx_launch"
    case recovery = "dfx_recovery"
    case engineRestart = "dfx_engine_restart"
    case crash = "dfx_crash"
    case hangarClang = "dfx_hangar_clang"
    case midAirCrunch = "dfx_midair_crunch"
    case lastLife = "dfx_last_life"
    case cue = "dfx_cue"
}

@MainActor
final class CleanRoomSoundPlayer {
    private let audioEngine = AVAudioEngine()
    private let bundle: Bundle?
    private var buffers: [ShellSoundEvent: AVAudioPCMBuffer] = [:]
    private var sfxPlayers: [AVAudioPlayerNode] = []
    private var nextSfxIndex = 0
    private var enginePlayers: [AVAudioPlayerNode] = []
    private var engineVarispeeds: [AVAudioUnitVarispeed] = []
    private var enginePanners: [AVAudioMixerNode] = []
    private var engineVolumes: [Float] = [0, 0, 0, 0]
    private var isMuted = false
    private let playerDetune: [Float] = [0.97, 1.00, 1.03, 1.06]
    private let engineEvents: [ShellSoundEvent] = [.engine0, .engine1, .engine2, .engine3]

    init(bundle: Bundle?) {
        self.bundle = bundle
        for event in ShellSoundEvent.allCases {
            guard let url = bundle?.url(forResource: event.rawValue, withExtension: "wav"),
                  let buffer = Self.loadBuffer(from: url) else { continue }
            buffers[event] = buffer
        }

        let monoFormat = buffers[.engineLoop]?.format
            ?? buffers[.shot]?.format
            ?? AVAudioFormat(standardFormatWithSampleRate: 22_050, channels: 1)
        let stereoFormat = audioEngine.mainMixerNode.outputFormat(forBus: 0)

        for _ in 0..<8 {
            let player = AVAudioPlayerNode()
            audioEngine.attach(player)
            audioEngine.connect(player, to: audioEngine.mainMixerNode, format: monoFormat)
            sfxPlayers.append(player)
        }

        for _ in 0..<4 {
            let player = AVAudioPlayerNode()
            let varispeed = AVAudioUnitVarispeed()
            let panner = AVAudioMixerNode()
            varispeed.rate = 1.0
            player.volume = 0
            audioEngine.attach(player)
            audioEngine.attach(varispeed)
            audioEngine.attach(panner)
            audioEngine.connect(player, to: varispeed, format: monoFormat)
            audioEngine.connect(varispeed, to: panner, format: monoFormat)
            audioEngine.connect(panner, to: audioEngine.mainMixerNode, format: stereoFormat)
            enginePlayers.append(player)
            engineVarispeeds.append(varispeed)
            enginePanners.append(panner)
        }

        do {
            try audioEngine.start()
            for index in 0..<enginePlayers.count {
                let event = engineEvents[index % engineEvents.count]
                if let loopBuffer = buffers[event] ?? buffers[.engineLoop] {
                    enginePlayers[index].scheduleBuffer(loopBuffer, at: nil, options: .loops)
                    enginePlayers[index].play()
                }
            }
        } catch {
            // Audio hardware unavailable; continue silently.
        }
    }

    static func pan(forArenaX x: Double) -> Float {
        let normalized = (x / 1920.0) * 2.0 - 1.0
        return Float(max(-1.0, min(1.0, normalized)) * 0.72)
    }

    private static func loadBuffer(from url: URL) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let frameCount = AVAudioFrameCount(file.length)
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frameCount) else {
            return nil
        }
        do {
            try file.read(into: buffer)
            return buffer
        } catch {
            return nil
        }
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        audioEngine.mainMixerNode.outputVolume = muted ? 0 : 1
        if muted {
            silenceEngines()
        }
    }

    func play(_ event: ShellSoundEvent, pan: Float = 0) {
        guard !isMuted,
              audioEngine.isRunning,
              let buffer = buffers[event],
              !sfxPlayers.isEmpty else { return }
        let player = sfxPlayers[nextSfxIndex % sfxPlayers.count]
        nextSfxIndex += 1
        player.pan = max(-0.85, min(0.85, pan))
        switch event {
        case .cue:
            player.volume = 0.42
        case .engineRestart:
            player.volume = 0.50
        case .recovery:
            player.volume = 0.55
        case .hangarClang:
            player.volume = 0.72
        case .midAirCrunch:
            player.volume = 0.78
        case .lastLife:
            player.volume = 0.52
        case .crash:
            player.volume = 0.72
        case .shot:
            player.volume = 0.50
        default:
            player.volume = 0.55
        }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying {
            player.play()
        }
    }

    func updateEngines(planes: [CombatPlaneState], active: Bool) {
        guard audioEngine.isRunning else { return }
        let runningCount = active && !isMuted
            ? planes.filter { isEngineRunning(for: $0) }.count
            : 0
        let baseGain: Float = runningCount > 0 ? Float(0.16 / sqrt(Double(runningCount))) : 0

        for index in 0..<enginePlayers.count {
            let plane = planes.first { $0.playerID == index }
            let shouldRun = active && !isMuted && (plane.map(isEngineRunning) ?? false)
            let targetVolume: Float = shouldRun ? baseGain : 0
            let current = engineVolumes[index]
            let smoothing: Float = shouldRun ? 0.25 : 0.40
            let nextVolume = abs(targetVolume - current) < 0.004 ? targetVolume : current + (targetVolume - current) * smoothing
            engineVolumes[index] = nextVolume
            enginePlayers[index].volume = nextVolume

            if shouldRun, let plane {
                enginePanners[index].pan = Self.pan(forArenaX: plane.flight.position.x)
                if let speed = plane.originalFlight?.speed {
                    // Recovered Amiga pitch formula (0x00c4fc5e): period = 0x27c - (speed >> 1).
                    let period = Double(max(200, 0x27C - (speed >> 1)))
                    let rate = Float(Double(0x27C) / period) * playerDetune[index % playerDetune.count]
                    engineVarispeeds[index].rate = max(0.75, min(2.6, rate))
                }
            }
        }
    }

    func silenceEngines() {
        for index in 0..<enginePlayers.count {
            engineVolumes[index] = 0
            enginePlayers[index].volume = 0
        }
    }

    func stop() {
        silenceEngines()
        for player in sfxPlayers {
            player.stop()
        }
        for player in enginePlayers {
            player.stop()
        }
        audioEngine.stop()
    }

    private func isEngineRunning(for plane: CombatPlaneState) -> Bool {
        guard plane.isAlive, let mode = plane.originalFlight?.mode else { return false }
        return mode == .runway || mode == .flight
    }
}
