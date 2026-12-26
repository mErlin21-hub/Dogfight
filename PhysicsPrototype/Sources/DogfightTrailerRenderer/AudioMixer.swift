import Foundation

/// Offline 44.1 kHz stereo Float32 mixer combining the 14 clean-room WAV SFX
/// with a synthesized upbeat 130 BPM retro arcade backing track.
final class TrailerAudioMixer {
    static let sampleRate: Double = 44_100.0
    static let sampleRateInt: Int = 44_100

    let totalFrames: Int
    var left: [Float]
    var right: [Float]
    private var samples: [String: [Float]] = [:]

    init(duration: Double, audioDir: String) {
        self.totalFrames = Int((duration * Self.sampleRate).rounded())
        self.left = [Float](repeating: 0, count: totalFrames)
        self.right = [Float](repeating: 0, count: totalFrames)

        let names = [
            "dfx_shot", "dfx_launch", "dfx_recovery", "dfx_engine_restart",
            "dfx_crash", "dfx_hangar_clang", "dfx_midair_crunch", "dfx_last_life",
            "dfx_cue", "dfx_engine_0", "dfx_engine_1", "dfx_engine_2", "dfx_engine_3"
        ]
        for name in names {
            let path = "\(audioDir)/\(name).wav"
            if let pcm = Self.loadWavMono(path: path, targetRate: Self.sampleRate) {
                samples[name] = pcm
            } else {
                fputs("Warning: missing or unreadable WAV: \(path)\n", stderr)
            }
        }
    }

    static func panForArenaX(_ x: Double) -> Float {
        let n = (x / 1920.0) * 2.0 - 1.0
        return Float(max(-1.0, min(1.0, n)) * 0.72)
    }

    func stamp(_ name: String, atTime time: Double, pan: Float = 0, gain: Float = 0.5, rate: Double = 1.0) {
        guard let src = samples[name], !src.isEmpty, rate > 0.05 else { return }
        let start = Int((time * Self.sampleRate).rounded())
        if start >= totalFrames { return }
        let lGain = gain * min(1.0, 1.0 - max(0.0, pan))
        let rGain = gain * min(1.0, 1.0 + min(0.0, pan))

        let maxOut = Int(Double(src.count - 1) / rate)
        let begin = max(0, -start)
        let end = min(maxOut, totalFrames - start - 1)
        if begin > end { return }

        for i in begin...end {
            let pos = Double(i) * rate
            let idx = Int(pos)
            let frac = Float(pos - Double(idx))
            let s0 = src[idx]
            let s1 = idx + 1 < src.count ? src[idx + 1] : s0
            let val = s0 + (s1 - s0) * frac
            let outIdx = start + i
            left[outIdx] += val * lGain
            right[outIdx] += val * rGain
        }
    }

    /// Stamps a subtle looped engine hum chunk for a plane slice `[t0, t1)`.
    func stampEngineSlice(_ engineName: String, t0: Double, t1: Double, pan: Float, gain: Float, rate: Double) {
        guard let src = samples[engineName], src.count > 16, gain > 0.002 else { return }
        let i0 = max(0, Int((t0 * Self.sampleRate).rounded()))
        let i1 = min(totalFrames, Int((t1 * Self.sampleRate).rounded()))
        guard i1 > i0 else { return }
        let lGain = gain * min(1.0, 1.0 - max(0.0, pan))
        let rGain = gain * min(1.0, 1.0 + min(0.0, pan))
        let countD = Double(src.count)
        for i in i0..<i1 {
            let phase = (Double(i) * rate).truncatingRemainder(dividingBy: countD)
            let idx = Int(phase)
            let frac = Float(phase - Double(idx))
            let s0 = src[idx]
            let s1 = src[(idx + 1) % src.count]
            let val = s0 + (s1 - s0) * frac
            left[i] += val * lGain
            right[i] += val * rGain
        }
    }

    /// Clean-room 130 BPM retro arcade pulse bed that ducks smoothly into the end-card fanfare.
    func renderRetroBed(duration: Double, fadeOutStart: Double) {
        let bpm = 130.0
        let beatDur = 60.0 / bpm
        let stepDur = beatDur * 0.25 // 16th notes
        let totalSteps = Int(duration / stepDur)

        // D minor -> Bb major -> F major -> C major energetic sky-battle progression
        let bassRoots: [Double] = [73.42, 58.27, 87.31, 65.41]
        let arpChords: [[Double]] = [
            [293.66, 349.23, 440.00, 587.33],
            [233.08, 293.66, 349.23, 466.16],
            [261.63, 349.23, 440.00, 523.25],
            [261.63, 329.63, 392.00, 523.25],
        ]

        var noiseState: UInt64 = 0xCAFEBABE12345678
        func randNoise() -> Float {
            noiseState = noiseState &* 6364136223846793005 &+ 1442695040888963407
            let u = Float(noiseState >> 40) / Float(1 << 24)
            return u * 2.0 - 1.0
        }

        var bassPhase = 0.0
        var arpPhase = 0.0

        for step in 0..<totalSteps {
            let bar = (step / 16) % 4
            let stepInBar = step % 16
            let t0 = Double(step) * stepDur
            let t1 = min(duration, t0 + stepDur)
            let i0 = Int((t0 * Self.sampleRate).rounded())
            let i1 = min(totalFrames, Int((t1 * Self.sampleRate).rounded()))
            guard i1 > i0 else { break }

            let bassHz = bassRoots[bar] * ((stepInBar % 4 == 2) ? 2.0 : 1.0)
            let arpHz = arpChords[bar][stepInBar % 4]
            let isKick = (stepInBar % 4 == 0)
            let isSnare = (stepInBar == 4 || stepInBar == 12)
            let isHat = (stepInBar % 2 == 1)

            for i in i0..<i1 {
                let t = Double(i) / Self.sampleRate
                let localT = Double(i - i0) / Self.sampleRate

                // Smooth fade in (0..0.6s) and duck before end-card fanfare
                let fadeIn = min(1.0, t / 0.6)
                let fadeOut: Double
                if t <= fadeOutStart {
                    fadeOut = 1.0
                } else {
                    fadeOut = max(0.0, 1.0 - (t - fadeOutStart) / 2.2)
                }
                let env = Float(fadeIn * fadeOut)
                if env <= 0.001 { continue }

                var mono: Float = 0

                // Punchy bass pulse
                bassPhase += bassHz / Self.sampleRate
                if bassPhase >= 1.0 { bassPhase -= 1.0 }
                let bassEnv = Float(exp(-localT * 14.0))
                let bassWave: Float = bassPhase < 0.35 ? 1.0 : -1.0
                mono += bassWave * bassEnv * 0.085

                // Bright chiptune arpeggio
                arpPhase += arpHz / Self.sampleRate
                if arpPhase >= 1.0 { arpPhase -= 1.0 }
                let arpEnv = Float(exp(-localT * 20.0))
                let arpWave: Float = arpPhase < 0.25 ? 1.0 : -1.0
                let arpPan: Float = (stepInBar % 2 == 0) ? -0.35 : 0.35
                let arpSig = arpWave * arpEnv * 0.042

                // Kick drum
                if isKick {
                    let pitch = 135.0 * exp(-localT * 28.0) + 46.0
                    let kickEnv = Float(exp(-localT * 18.0))
                    mono += Float(sin(2.0 * .pi * pitch * localT)) * kickEnv * 0.16
                }

                // Crisp noise snare
                if isSnare {
                    let snEnv = Float(exp(-localT * 26.0))
                    mono += randNoise() * snEnv * 0.085
                }

                // Soft hi-hat
                if isHat {
                    let htEnv = Float(exp(-localT * 65.0))
                    mono += randNoise() * htEnv * 0.024
                }

                left[i] += (mono + arpSig * (1.0 - max(0, arpPan))) * env
                right[i] += (mono + arpSig * (1.0 + min(0, arpPan))) * env
            }
        }
    }

    func exportInterleavedInt16() -> [Int16] {
        var out = [Int16](repeating: 0, count: totalFrames * 2)
        for i in 0..<totalFrames {
            let l = Float(tanh(Double(left[i]) * 1.15)) * 0.92
            let r = Float(tanh(Double(right[i]) * 1.15)) * 0.92
            out[i * 2] = Int16(max(-32767.0, min(32767.0, l * 32767.0)))
            out[i * 2 + 1] = Int16(max(-32767.0, min(32767.0, r * 32767.0)))
        }
        return out
    }

    private static func loadWavMono(path: String, targetRate: Double) -> [Float]? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), data.count > 44 else {
            return nil
        }
        let bytes = [UInt8](data)
        func u16(_ off: Int) -> UInt16 {
            UInt16(bytes[off]) | (UInt16(bytes[off + 1]) << 8)
        }
        func u32(_ off: Int) -> UInt32 {
            UInt32(bytes[off]) | (UInt32(bytes[off + 1]) << 8) | (UInt32(bytes[off + 2]) << 16) | (UInt32(bytes[off + 3]) << 24)
        }

        guard String(bytes: bytes[0..<4], encoding: .ascii) == "RIFF",
              String(bytes: bytes[8..<12], encoding: .ascii) == "WAVE" else { return nil }

        var offset = 12
        var channels = 1
        var srcRate = 22050.0
        var bits = 16
        var dataStart = -1
        var dataLen = 0

        while offset + 8 <= bytes.count {
            let id = String(bytes: bytes[offset..<(offset + 4)], encoding: .ascii) ?? ""
            let size = Int(u32(offset + 4))
            let body = offset + 8
            if id == "fmt " && size >= 16 && body + 16 <= bytes.count {
                channels = max(1, Int(u16(body + 2)))
                srcRate = Double(u32(body + 4))
                bits = Int(u16(body + 14))
            } else if id == "data" {
                dataStart = body
                dataLen = min(size, bytes.count - body)
                break
            }
            offset = body + size + (size & 1)
        }

        guard dataStart >= 0, bits == 16, srcRate > 1000 else { return nil }
        let frameSize = 2 * channels
        let srcFrames = dataLen / frameSize
        guard srcFrames > 0 else { return nil }

        var mono = [Float](repeating: 0, count: srcFrames)
        for i in 0..<srcFrames {
            let p = dataStart + i * frameSize
            let s = Int16(bitPattern: u16(p))
            mono[i] = Float(s) / 32768.0
        }

        if abs(srcRate - targetRate) < 1.0 { return mono }
        let ratio = srcRate / targetRate
        let dstCount = Int(Double(srcFrames - 1) / ratio)
        var resampled = [Float](repeating: 0, count: max(1, dstCount))
        for i in 0..<resampled.count {
            let pos = Double(i) * ratio
            let idx = Int(pos)
            let frac = Float(pos - Double(idx))
            let a = mono[idx]
            let b = idx + 1 < mono.count ? mono[idx + 1] : a
            resampled[i] = a + (b - a) * frac
        }
        return resampled
    }
}
