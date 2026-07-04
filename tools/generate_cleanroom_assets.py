#!/usr/bin/env python3
"""Generate clean-room Dogfight replacement assets for the Swift prototype."""

from __future__ import annotations

import math
import random
import wave
from pathlib import Path


SAMPLE_RATE = 22_050
OUTPUT_DIR = Path("PhysicsPrototype/Sources/DogfightMacShell/Resources/Audio")


def clamp(value: float, lower: float = -1.0, upper: float = 1.0) -> float:
    return max(lower, min(upper, value))


def write_wav(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = bytearray()
    for sample in samples:
        pcm.extend(int(clamp(sample) * 32767).to_bytes(2, byteorder="little", signed=True))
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


def shot() -> list[float]:
    total = int(SAMPLE_RATE * 0.14)
    rng = random.Random(0x5107)
    values = []
    phase = 0.0
    for index in range(total):
        progress = index / total
        frequency = 1380 - progress * 760
        phase += 2 * math.pi * frequency / SAMPLE_RATE
        tone = math.sin(phase) * 0.72 + math.sin(phase * 2.01) * 0.18
        noise = (rng.random() * 2 - 1) * 0.22
        values.append((tone + noise) * envelope(index, total, attack=0.004, decay_power=2.6))
    return values


def launch() -> list[float]:
    total = int(SAMPLE_RATE * 0.30)
    values = []
    phase = 0.0
    for index in range(total):
        progress = index / total
        frequency = 130 + progress * 210
        phase += 2 * math.pi * frequency / SAMPLE_RATE
        buzz = math.sin(phase) * 0.55 + math.sin(phase * 1.99) * 0.22 + math.sin(phase * 3.01) * 0.08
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
        flutter = math.sin(phase) * 0.46 + math.sin(phase * 0.51) * 0.18
        noise = (rng.random() * 2 - 1) * 0.12
        pulse = 0.62 + 0.38 * math.sin(2 * math.pi * 18 * index / SAMPLE_RATE)
        values.append((flutter + noise) * pulse * envelope(index, total, attack=0.025, decay_power=1.1))
    return values


def crash() -> list[float]:
    total = int(SAMPLE_RATE * 1.05)
    rng = random.Random(0xC2A5)
    values = []
    low_phase = 0.0
    for index in range(total):
        progress = index / total
        low_phase += 2 * math.pi * (88 - progress * 34) / SAMPLE_RATE
        crack = (rng.random() * 2 - 1) * (1 - progress) ** 2.1
        rumble = math.sin(low_phase) * (1 - progress) ** 1.3
        values.append((crack * 0.78 + rumble * 0.55) * envelope(index, total, attack=0.002, decay_power=0.7))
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
        tone = math.sin(phase_a) * 0.38 + math.sin(phase_b) * 0.16
        values.append(tone * gate * envelope(index, total, attack=0.04, decay_power=0.35))
    return values


def main() -> int:
    assets = {
        "dfx_shot.wav": shot(),
        "dfx_launch.wav": launch(),
        "dfx_recovery.wav": recovery(),
        "dfx_crash.wav": crash(),
        "dfx_cue.wav": cue(),
    }
    for filename, samples in assets.items():
        write_wav(OUTPUT_DIR / filename, samples)
        print(OUTPUT_DIR / filename)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())