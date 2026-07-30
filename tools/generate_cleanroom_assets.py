#!/usr/bin/env python3
"""Generate clean-room Dogfight replacement assets for the Swift prototype."""

from __future__ import annotations

import math
import random
import wave
from pathlib import Path


SAMPLE_RATE = 11_025
OUTPUT_DIR = Path("PhysicsPrototype/Sources/DogfightMacShell/Resources/Audio")


def clamp(value: float, lower: float = -1.0, upper: float = 1.0) -> float:
    return max(lower, min(upper, value))


def write_wav(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = bytearray()
    for sample in samples:
        pcm.append(round((clamp(sample) * 0.5 + 0.5) * 255))
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(1)
        wav.setframerate(SAMPLE_RATE)
        wav.writeframes(bytes(pcm))


def envelope(index: int, total: int, attack: float = 0.02, decay_power: float = 1.8) -> float:
    progress = index / max(1, total - 1)
    attack_gain = min(1.0, progress / max(0.0001, attack))
    decay_gain = (1.0 - progress) ** decay_power
    return attack_gain * decay_gain


def shot() -> list[float]:
    total = int(SAMPLE_RATE * 0.51)
    rng = random.Random(0x5107)
    values = []
    phase = 0.0
    for index in range(total):
        progress = index / total
        frequency = 980 - progress * 620
        phase += 2 * math.pi * frequency / SAMPLE_RATE
        pulse = 1.0 if math.sin(phase) >= 0 else -1.0
        noise = (rng.random() * 2 - 1) * 0.30
        rattle = 0.72 + 0.28 * (1 if (index // 29) % 2 == 0 else 0)
        values.append((pulse * 0.68 + noise) * rattle * envelope(index, total, attack=0.002, decay_power=2.2))
    return values


def launch() -> list[float]:
    total = int(SAMPLE_RATE * 0.30)
    values = []
    phase = 0.0
    for index in range(total):
        progress = index / total
        frequency = 130 + progress * 210
        phase += 2 * math.pi * frequency / SAMPLE_RATE
        fundamental = 1.0 if math.sin(phase) >= 0 else -1.0
        buzz = fundamental * 0.55 + math.sin(phase * 1.99) * 0.20
        tremolo = 0.78 + 0.22 * math.sin(2 * math.pi * 12 * index / SAMPLE_RATE)
        values.append(buzz * tremolo * envelope(index, total, attack=0.05, decay_power=0.55))
    return values


def recovery() -> list[float]:
    total = int(SAMPLE_RATE * 0.82)
    rng = random.Random(0x57A11)
    values = []
    phase = 0.0
    for index in range(total):
        progress = index / total
        frequency = 520 + math.sin(progress * math.pi * 5) * 90 - progress * 140
        phase += 2 * math.pi * frequency / SAMPLE_RATE
        flutter = (1.0 if math.sin(phase) >= 0 else -1.0) * 0.42 + math.sin(phase * 0.51) * 0.18
        noise = (rng.random() * 2 - 1) * 0.12
        pulse = 0.62 + 0.38 * math.sin(2 * math.pi * 18 * index / SAMPLE_RATE)
        values.append((flutter + noise) * pulse * envelope(index, total, attack=0.025, decay_power=1.1))
    return values


def engine_restart() -> list[float]:
    total = int(SAMPLE_RATE * 0.42)
    values = []
    phase = 0.0
    for index in range(total):
        progress = index / total
        frequency = 92 + progress * 230
        phase += 2 * math.pi * frequency / SAMPLE_RATE
        pulse = 1.0 if math.sin(phase) >= 0 else -1.0
        harmonic = math.sin(phase * 1.98) * 0.22
        sputter = 0.35 if progress < 0.32 and (index // 95) % 3 == 0 else 1.0
        gain = envelope(index, total, attack=0.035, decay_power=0.28)
        values.append((pulse * 0.48 + harmonic) * sputter * gain)
    return values


def crash() -> list[float]:
    total = int(SAMPLE_RATE * 1.78)
    rng = random.Random(0xC2A5)
    values = []
    low_phase = 0.0
    for index in range(total):
        progress = index / total
        low_phase += 2 * math.pi * (88 - progress * 34) / SAMPLE_RATE
        crack = (rng.random() * 2 - 1) * (1 - progress) ** 1.5
        rumble = (1.0 if math.sin(low_phase) >= 0 else -1.0) * (1 - progress) ** 1.1
        sputter = 1.0 if (index // 47) % 3 else 0.35
        values.append((crack * 0.68 + rumble * 0.48) * sputter * envelope(index, total, attack=0.002, decay_power=0.55))
    return values


def cue() -> list[float]:
    total = int(SAMPLE_RATE * 2.25)
    notes = [196.0, 246.94, 293.66, 392.0, 329.63, 246.94]
    values = []
    phase_a = 0.0
    phase_b = 0.0
    for index in range(total):
        progress = index / total
        note = notes[int(progress * len(notes)) % len(notes)]
        phase_a += 2 * math.pi * note / SAMPLE_RATE
        phase_b += 2 * math.pi * (note * 1.505) / SAMPLE_RATE
        gate = 0.45 + 0.55 * (1 if (index // int(SAMPLE_RATE * 0.075)) % 2 == 0 else 0)
        tone = (1.0 if math.sin(phase_a) >= 0 else -1.0) * 0.34 + math.sin(phase_b) * 0.14
        values.append(tone * gate * envelope(index, total, attack=0.04, decay_power=0.35))
    return values


def main() -> int:
    assets = {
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