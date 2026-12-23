#!/usr/bin/env python3
"""Generate clean-room Dogfight replacement assets for the Swift prototype."""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path


SAMPLE_RATE = 22_050
OUTPUT_DIR = Path("PhysicsPrototype/Sources/DogfightMacShell/Resources/Audio")


def clamp(value: float, lower: float = -1.0, upper: float = 1.0) -> float:
    return max(lower, min(upper, value))


def lowpass(samples: list[float], cutoff_hz: float) -> list[float]:
    if not samples:
        return samples
    dt = 1.0 / SAMPLE_RATE
    rc = 1.0 / (2.0 * math.pi * max(20.0, cutoff_hz))
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    state = 0.0
    for i, x in enumerate(samples):
        state += alpha * (x - state)
        out[i] = state
    return out


def normalize(samples: list[float], peak: float = 0.88) -> list[float]:
    max_abs = max((abs(s) for s in samples), default=0.0)
    if max_abs <= 1e-6:
        return samples
    gain = peak / max_abs
    return [clamp(s * gain) for s in samples]


def write_wav(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = bytearray()
    for sample in samples:
        pcm.extend(struct.pack("<h", int(round(clamp(sample) * 32_767.0))))
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SAMPLE_RATE)
        wav.writeframes(bytes(pcm))


def envelope(index: int, total: int, attack: float = 0.02, decay_power: float = 1.8) -> float:
    progress = index / max(1, total - 1)
    attack_gain = min(1.0, progress / max(0.0001, attack))
    decay_gain = (1.0 - progress) ** decay_power
    return attack_gain * decay_gain


def engine_loop() -> list[float]:
    """Seamless 32-cycle warm biplane engine loop (55.125 Hz, zero click on wrap)."""
    samples_per_cycle = 400
    cycles = 32
    total = samples_per_cycle * cycles
    f0 = SAMPLE_RATE / samples_per_cycle  # 55.125 Hz exact integer period
    rng = random.Random(0xE4614E)

    raw_noise = [rng.random() * 2.0 - 1.0 for _ in range(total)]
    air = lowpass(raw_noise, 480.0)
    # Crossfade noise tail into head for a seamless loop.
    fade = 600
    for i in range(fade):
        t = i / fade
        air[i] = air[i] * t + air[total - fade + i] * (1.0 - t)

    values: list[float] = []
    for i in range(total):
        t = i / SAMPLE_RATE
        phase = 2.0 * math.pi * f0 * t
        # Piston firing harmonics (warm, slightly brassy prop hum).
        piston = (
            math.sin(phase) * 0.48
            + math.sin(phase * 2.0) * 0.30
            + math.sin(phase * 3.0) * 0.16
            + math.sin(phase * 4.0) * 0.10
            + math.sin(phase * 6.0) * 0.05
        )
        # Soft saturation for mild vintage grit.
        piston = math.tanh(piston * 1.45)
        # Exact-cycle propeller blade flutter (8 cycles per loop = 13.78 Hz).
        blade_am = 0.80 + 0.20 * math.sin(2.0 * math.pi * (8.0 / total) * i)
        values.append(piston * blade_am + air[i] * 0.22)

    return normalize(lowpass(values, 920.0), peak=0.72)


def shot() -> list[float]:
    """Punchy vintage machine-gun burst (~0.51 s)."""
    total = int(SAMPLE_RATE * 0.51)
    rng = random.Random(0x5107)
    noise = lowpass([rng.random() * 2.0 - 1.0 for _ in range(total)], 2_600.0)
    values: list[float] = []
    phase = 0.0
    for i in range(total):
        progress = i / total
        frequency = 420.0 * ((1.0 - progress) ** 1.4) + 75.0
        phase += 2.0 * math.pi * frequency / SAMPLE_RATE
        pop = math.tanh(math.sin(phase) * 1.8) * ((1.0 - progress) ** 3.2)
        crack = noise[i] * ((1.0 - progress) ** 2.4)
        # Subtle twin-breech rattle in first 160 ms.
        rattle = 1.0
        if progress < 0.32:
            rattle = 0.68 + 0.32 * (1.0 if (i // 520) % 2 == 0 else 0.0)
        gain = envelope(i, total, attack=0.002, decay_power=1.6)
        values.append((pop * 0.62 + crack * 0.78) * rattle * gain)
    return normalize(lowpass(values, 3_200.0), peak=0.88)


def launch() -> list[float]:
    """Rising starter ignition / prop catch (~0.30 s)."""
    total = int(SAMPLE_RATE * 0.30)
    rng = random.Random(0x1A04)
    noise = lowpass([rng.random() * 2.0 - 1.0 for _ in range(total)], 1_100.0)
    values: list[float] = []
    phase = 0.0
    for i in range(total):
        progress = i / total
        frequency = 95.0 + progress * 145.0
        phase += 2.0 * math.pi * frequency / SAMPLE_RATE
        piston = math.tanh((math.sin(phase) * 0.65 + math.sin(phase * 2.0) * 0.35) * 1.5)
        chug = 0.70 + 0.30 * math.sin(2.0 * math.pi * 16.0 * i / SAMPLE_RATE)
        gain = envelope(i, total, attack=0.04, decay_power=0.45)
        values.append((piston * 0.80 + noise[i] * 0.28) * chug * gain)
    return normalize(lowpass(values, 1_500.0), peak=0.82)


def recovery() -> list[float]:
    """Stall entry engine sputter and sag (~0.82 s)."""
    total = int(SAMPLE_RATE * 0.82)
    rng = random.Random(0x57A11)
    wind = lowpass([rng.random() * 2.0 - 1.0 for _ in range(total)], 900.0)
    values: list[float] = []
    phase = 0.0
    for i in range(total):
        progress = i / total
        sag = 260.0 * ((1.0 - progress) ** 1.15) + 68.0
        wobble = math.sin(progress * math.pi * 7.5) * 28.0 * (1.0 - progress)
        phase += 2.0 * math.pi * (sag + wobble) / SAMPLE_RATE
        body = math.tanh((math.sin(phase) * 0.55 + math.sin(phase * 0.5) * 0.35) * 1.4)
        # Irregular coughs/cutouts.
        cough = 0.25 if ((i // 1_450) % 4 == 1 and progress > 0.15) else 1.0
        gain = envelope(i, total, attack=0.02, decay_power=0.95)
        values.append((body * cough * 0.72 + wind[i] * 0.38) * gain)
    return normalize(lowpass(values, 1_300.0), peak=0.82)


def engine_restart() -> list[float]:
    """Brief cough followed by confident upward engine catch (~0.42 s)."""
    total = int(SAMPLE_RATE * 0.42)
    values: list[float] = []
    phase = 0.0
    for i in range(total):
        progress = i / total
        frequency = 110.0 + (progress ** 0.85) * 180.0
        phase += 2.0 * math.pi * frequency / SAMPLE_RATE
        piston = math.tanh((math.sin(phase) * 0.62 + math.sin(phase * 2.0) * 0.32 + math.sin(phase * 3.0) * 0.14) * 1.45)
        cough = 0.30 if progress < 0.28 and (i // 780) % 3 == 0 else 1.0
        gain = envelope(i, total, attack=0.03, decay_power=0.25)
        values.append(piston * cough * gain)
    return normalize(lowpass(values, 1_600.0), peak=0.82)


def crash() -> list[float]:
    """Deep explosion boom, roar, and crackling debris (~1.78 s)."""
    total = int(SAMPLE_RATE * 1.78)
    rng = random.Random(0xC2A5)
    raw_noise = [rng.random() * 2.0 - 1.0 for _ in range(total)]
    roar = lowpass(raw_noise, 520.0)
    crackle = lowpass(raw_noise, 2_200.0)
    values: list[float] = []
    phase = 0.0
    for i in range(total):
        progress = i / total
        freq = 110.0 * ((1.0 - progress) ** 1.8) + 30.0
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        boom = math.tanh(math.sin(phase) * 2.1) * ((1.0 - progress) ** 1.25)
        burst = crackle[i] * ((1.0 - progress) ** 2.6) * (0.65 + 0.35 * (1.0 if (i // 420) % 3 else 0.2))
        rumble = roar[i] * ((1.0 - progress) ** 0.95)
        gain = envelope(i, total, attack=0.002, decay_power=0.35)
        values.append((boom * 0.68 + rumble * 0.72 + burst * 0.42) * gain)
    return normalize(lowpass(values, 2_600.0), peak=0.92)


def cue() -> list[float]:
    """Clean retro arcade start / victory fanfare (~2.25 s)."""
    total = int(SAMPLE_RATE * 2.25)
    notes = [
        (0.00, 0.22, 261.63),  # C4
        (0.22, 0.44, 329.63),  # E4
        (0.44, 0.66, 392.00),  # G4
        (0.66, 1.12, 523.25),  # C5
        (1.12, 1.38, 392.00),  # G4
        (1.38, 2.25, 523.25),  # C5 sustain
    ]
    values = [0.0] * total
    phase_a = 0.0
    phase_b = 0.0
    for i in range(total):
        t = i / SAMPLE_RATE
        freq = notes[-1][2]
        local = 0.0
        dur = 0.5
        for start, end, note_freq in notes:
            if start <= t < end:
                freq = note_freq
                local = t - start
                dur = end - start
                break
        phase_a += 2.0 * math.pi * freq / SAMPLE_RATE
        phase_b += 2.0 * math.pi * (freq * 1.498) / SAMPLE_RATE
        note_attack = min(1.0, local / 0.015)
        note_decay = max(0.0, 1.0 - (local / max(0.05, dur)) * 0.45)
        tone = math.tanh(math.sin(phase_a) * 1.3) * 0.52 + math.sin(phase_a * 2.0) * 0.16 + math.sin(phase_b) * 0.18
        tail = envelope(i, total, attack=0.01, decay_power=0.55)
        values[i] = tone * note_attack * note_decay * tail
    return normalize(lowpass(values, 2_400.0), peak=0.78)


def main() -> int:
    assets = {
        "dfx_engine_loop.wav": engine_loop(),
        "dfx_shot.wav": shot(),
        "dfx_launch.wav": launch(),
        "dfx_recovery.wav": recovery(),
        "dfx_engine_restart.wav": engine_restart(),
        "dfx_crash.wav": crash(),
        "dfx_cue.wav": cue(),
    }
    for filename, samples in assets.items():
        write_wav(OUTPUT_DIR / filename, samples)
        print(OUTPUT_DIR / filename)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
