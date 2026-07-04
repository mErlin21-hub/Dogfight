#!/usr/bin/env python3
"""Extract local-only original Dogfight reference assets from emulator RAM dumps.

This tool is for measurement/testing only. It writes recovered original samples,
screenshots, and manifests into an ignored local-reference directory.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import wave
from dataclasses import asdict, dataclass
from pathlib import Path


PAL_COLOR_CLOCK_HZ = 3_546_895


@dataclass(frozen=True)
class PaulaSample:
    name: str
    address: int
    length_words: int
    period: int
    volume: int
    call_site: str
    note: str

    @property
    def length_bytes(self) -> int:
        return self.length_words * 2

    @property
    def sample_rate(self) -> int:
        return round(PAL_COLOR_CLOCK_HZ / self.period)


SAMPLES = [
    PaulaSample(
        name="crash_explosion_77a0",
        address=0x77A0,
        length_words=0x1D00,
        period=0x01A8,
        volume=0x3F,
        call_site="0x00c4fb4a",
        note="Crash/explosion entry sound from 0x00c4fb44.",
    ),
    PaulaSample(
        name="shot_b1a0",
        address=0xB1A0,
        length_words=0x0854,
        period=0x01A8,
        volume=0x3F,
        call_site="0x00c4fd32",
        note="Projectile fire sound from 0x00c4fc94 shot path.",
    ),
    PaulaSample(
        name="recovery_c248",
        address=0xC248,
        length_words=0x06AE,
        period=0x0350,
        volume=0x3F,
        call_site="0x00c4fa9c",
        note="Recovery/stall entry sound from 0x00c4fa8e.",
    ),
    PaulaSample(
        name="launch_cfa4",
        address=0xCFA4,
        length_words=0x0272,
        period=0x0350,
        volume=0x3F,
        call_site="0x00c4f9c0",
        note="Pre-launch/runway arming sound from 0x00c4f994.",
    ),
    PaulaSample(
        name="large_d488",
        address=0xD488,
        length_words=0x28F8,
        period=0x017D,
        volume=0x3F,
        call_site="0x00c4f584",
        note="Large sample started from the 0x00c4f574 path; likely title/gameplay cue.",
    ),
]


SIGNATURES = {
    b"FORM": "iff_form",
    b"ILBM": "iff_ilbm",
    b"8SVX": "iff_8svx",
    b"ANIM": "iff_anim",
    b"M.K.": "protracker_mk",
    b"M!K!": "protracker_mk_alt",
    b"FLT4": "startracker_flt4",
    b"FLT8": "startracker_flt8",
    b"M&K!": "protracker_mk_64",
}


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_slice(data: bytes, offset: int, length: int, label: str) -> bytes:
    end = offset + length
    if offset < 0 or end > len(data):
        raise ValueError(f"{label} slice {offset:#x}..{end:#x} is outside RAM dump size {len(data):#x}")
    return data[offset:end]


def write_wav(path: Path, sample: PaulaSample, raw: bytes) -> None:
    pcm = bytearray()
    for byte in raw:
        signed = byte - 256 if byte >= 128 else byte
        pcm.extend(int(signed * 256).to_bytes(2, byteorder="little", signed=True))

    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(sample.sample_rate)
        wav.writeframes(bytes(pcm))


def scan_signatures(paths: list[Path]) -> list[dict[str, object]]:
    hits: list[dict[str, object]] = []
    for path in paths:
        if not path.exists():
            continue
        data = path.read_bytes()
        for signature, label in SIGNATURES.items():
            start = 0
            while True:
                index = data.find(signature, start)
                if index < 0:
                    break
                hits.append({"file": str(path), "offset": index, "signature": signature.decode("ascii"), "label": label})
                start = index + 1
    return hits


def copy_screenshots(output_dir: Path, pattern: str) -> list[dict[str, object]]:
    screenshot_dir = output_dir / "screenshots"
    screenshot_dir.mkdir(parents=True, exist_ok=True)
    copied: list[dict[str, object]] = []
    for source in sorted(Path("/tmp").glob(pattern)):
        target = screenshot_dir / source.name
        shutil.copy2(source, target)
        data = target.read_bytes()
        copied.append({"source": str(source), "path": str(target), "bytes": len(data), "sha256": sha256(data)})
    return copied


def write_index(output_dir: Path, samples: list[dict[str, object]], screenshots: list[dict[str, object]]) -> Path:
        cards = []
        for sample in samples:
                wav_path = Path(sample["wav_path"]).relative_to(output_dir)
                cards.append(
                        f"""
                        <section class="card">
                            <h2>{sample['name']}</h2>
                            <audio controls src="{wav_path.as_posix()}"></audio>
                            <dl>
                                <dt>Address</dt><dd>{sample['address_hex']}</dd>
                                <dt>Call site</dt><dd>{sample['call_site']}</dd>
                                <dt>Rate</dt><dd>{sample['sample_rate']} Hz</dd>
                                <dt>Length</dt><dd>{sample['length_bytes']} bytes</dd>
                            </dl>
                            <p>{sample['note']}</p>
                        </section>
                        """
                )

        images = []
        for screenshot in screenshots:
                image_path = Path(screenshot["path"]).relative_to(output_dir)
                images.append(
                        f"""
                        <figure>
                            <img src="{image_path.as_posix()}" alt="{image_path.name}">
                            <figcaption>{image_path.name}</figcaption>
                        </figure>
                        """
                )

        html = f"""<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Dogfight Original Local References</title>
    <style>
        body {{ margin: 24px; font: 15px/1.45 ui-monospace, SFMono-Regular, Menlo, monospace; background: #101418; color: #eef3f7; }}
        h1 {{ font-size: 24px; }}
        h2 {{ font-size: 16px; margin: 0 0 10px; }}
        .notice {{ max-width: 980px; color: #b9c4cd; }}
        .grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(280px, 1fr)); gap: 16px; margin: 20px 0 34px; }}
        .card, figure {{ border: 1px solid #2b3640; background: #171d23; padding: 14px; border-radius: 6px; }}
        audio {{ width: 100%; }}
        dl {{ display: grid; grid-template-columns: 88px 1fr; gap: 4px 10px; color: #cfd8df; }}
        dt {{ color: #8fa1af; }}
        img {{ width: 100%; height: auto; image-rendering: pixelated; background: #000; }}
        figcaption {{ margin-top: 8px; color: #b9c4cd; }}
    </style>
</head>
<body>
    <h1>Dogfight Original Local References</h1>
    <p class="notice">Local testing references extracted from emulator RAM/screenshots. Do not commit or ship these original assets.</p>
    <h2>Audio</h2>
    <main class="grid">{''.join(cards)}</main>
    <h2>Screenshots</h2>
    <section class="grid">{''.join(images)}</section>
</body>
</html>
"""
        index_path = output_dir / "index.html"
        index_path.write_text(html)
        return index_path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chip-ram", type=Path, default=Path("/tmp/dogfight-ram-000000-100000.bin"))
    parser.add_argument("--slow-ram", type=Path, default=Path("/tmp/dogfight-ram-00c00000-080000.bin"))
    parser.add_argument("--adf", type=Path, default=Path("Dogfight_Simulator_v1.2B_1994_Rhodes_Dan_FW.adf"))
    parser.add_argument("--executable", type=Path, default=Path("extracted/Back2Roots/1"))
    parser.add_argument("--output", type=Path, default=Path("local-reference/original-assets"))
    parser.add_argument("--screenshot-pattern", default="dogfight-fsuae*.png")
    args = parser.parse_args()

    chip_data = args.chip_ram.read_bytes()
    output_dir = args.output
    raw_dir = output_dir / "audio-raw"
    wav_dir = output_dir / "audio-wav"
    raw_dir.mkdir(parents=True, exist_ok=True)
    wav_dir.mkdir(parents=True, exist_ok=True)

    samples_manifest = []
    for sample in SAMPLES:
        raw = read_slice(chip_data, sample.address, sample.length_bytes, sample.name)
        raw_path = raw_dir / f"{sample.name}.s8"
        wav_path = wav_dir / f"{sample.name}.wav"
        raw_path.write_bytes(raw)
        write_wav(wav_path, sample, raw)
        entry = asdict(sample)
        entry.update(
            {
                "address_hex": f"0x{sample.address:06x}",
                "length_bytes": sample.length_bytes,
                "sample_rate": sample.sample_rate,
                "raw_path": str(raw_path),
                "wav_path": str(wav_path),
                "sha256": sha256(raw),
            }
        )
        samples_manifest.append(entry)

    signature_hits = scan_signatures([args.adf, args.executable, args.chip_ram, args.slow_ram])
    screenshots = copy_screenshots(output_dir, args.screenshot_pattern)
    index_path = write_index(output_dir, samples_manifest, screenshots)

    manifest = {
        "purpose": "Local-only original Dogfight reference assets for testing/measurement; do not ship or commit outputs.",
        "chip_ram": str(args.chip_ram),
        "slow_ram": str(args.slow_ram),
        "adf": str(args.adf),
        "executable": str(args.executable),
        "samples": samples_manifest,
        "screenshots": screenshots,
        "index": str(index_path),
        "signature_hits": signature_hits,
    }
    manifest_path = output_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")

    print(f"wrote {len(samples_manifest)} WAV references to {wav_dir}")
    print(f"copied {len(screenshots)} screenshots to {output_dir / 'screenshots'}")
    print(f"found {len(signature_hits)} common media signature hits")
    print(f"index: {index_path}")
    print(f"manifest: {manifest_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())