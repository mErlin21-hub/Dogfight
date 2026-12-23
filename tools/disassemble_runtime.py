#!/usr/bin/env python3
"""Disassemble the recovered Dogfight runtime memory block."""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Iterable

from capstone import CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000, Cs

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_RUNTIME = REPO_ROOT / "reverse-engineering" / "runtime" / "dogfight-runtime-region.bin"
DEFAULT_BASE = 0x00C4E830

LABELED_SPANS: tuple[tuple[str, int, int], ...] = (
    ("runtime bootstrap", 0x00C4E838, 0x90),
    ("display/background setup", 0x00C4EB1C, 0x188),
    ("setup/menu loop", 0x00C4EFF0, 0x160),
    ("slot assignment update", 0x00C4F216, 0x80),
    ("gameplay loop", 0x00C4F2B8, 0x232),
    ("game over/winner messaging", 0x00C4F4EA, 0x100),
    ("sprite commit, projectiles, cloud, HUD", 0x00C4F628, 0x23A),
    ("pause wait loop", 0x00C4F862, 0x60),
    ("plane init/respawn setup", 0x00C4F8D0, 0xC4),
    ("pre-launch gate", 0x00C4F994, 0x4E),
    ("active flight update", 0x00C4F9E2, 0xE2),
    ("recovery update", 0x00C4FAC4, 0x80),
    ("crash/respawn cycle", 0x00C4FB44, 0xA0),
    ("angle update", 0x00C4FBF2, 0x30),
    ("velocity from speed+heading", 0x00C4FC22, 0x2C),
    ("position integration", 0x00C4FC4E, 0x26),
    ("collision/ground gate", 0x00C4FC74, 0x20),
    ("shot spawn", 0x00C4FC94, 0xC8),
    ("control handlers", 0x00C4FD5C, 0xD0),
    ("descriptor commit", 0x00C4FF2A, 0x90),
)


def parse_int(value: str) -> int:
    return int(value, 0)


def disassemble(data: bytes, base: int, spans: Iterable[tuple[str, int, int]]) -> str:
    disassembler = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000)
    lines: list[str] = []

    for label, start, size in spans:
        offset = start - base
        lines.append(f"\n{label} @ 0x{start:08x}")
        if offset < 0 or offset >= len(data):
            lines.append("  outside runtime block")
            continue

        end = start + size
        span = data[offset:offset + size]
        for instruction in disassembler.disasm(span, start):
            if instruction.address + instruction.size > end:
                break
            lines.append(f"  {instruction.address:08x}: {instruction.mnemonic:<8} {instruction.op_str}")

    return "\n".join(lines).lstrip() + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runtime", type=Path, default=DEFAULT_RUNTIME, help="runtime block path")
    parser.add_argument("--base", type=parse_int, default=DEFAULT_BASE, help="base address of runtime block")
    parser.add_argument("--start", type=parse_int, help="single span start address")
    parser.add_argument("--size", type=parse_int, default=0x100, help="single span byte size")
    args = parser.parse_args()

    data = args.runtime.read_bytes()
    if args.start is None:
        spans = LABELED_SPANS
    else:
        spans = (("custom span", args.start, args.size),)

    print(disassemble(data=data, base=args.base, spans=spans), end="")


if __name__ == "__main__":
    main()
