# Local Original Reference Assets

The original ADF may be used as local research material for testing timing,
silhouette, palette, and sound feel. Do not commit or ship recovered original
art/audio. Generated outputs live under ignored `local-reference/`.

## Extract Current Local References

The previous FS-UAE session left full RAM dumps in `/tmp`, including chip RAM
with Paula sample data. From the repository root:

```sh
python3 tools/extract_reference_assets.py
```

The extractor writes:

- `local-reference/original-assets/audio-wav/*.wav`: playable local WAV copies
  of recovered original Paula samples.
- `local-reference/original-assets/audio-raw/*.s8`: raw signed 8-bit sample
  slices from chip RAM.
- `local-reference/original-assets/screenshots/*.png`: copied FS-UAE screenshots
  matching `/tmp/dogfight-fsuae*.png`.
- `local-reference/original-assets/index.html`: local review board with audio
  players and screenshot thumbnails.
- `local-reference/original-assets/manifest.json`: addresses, lengths, periods,
  hashes, and media-signature scan results.

## Confirmed Sound Samples

The runtime uses `0x00c4feda` to program Paula audio registers. These sample
pointers and parameters have been recovered from call sites:

| Name | Pointer | Length words | Period | Volume | Call site |
| --- | ---: | ---: | ---: | ---: | --- |
| Crash/explosion | `0x77a0` | `0x1d00` | `0x01a8` | `0x3f` | `0x00c4fb4a` |
| Shot | `0xb1a0` | `0x0854` | `0x01a8` | `0x3f` | `0x00c4fd32` |
| Recovery/stall | `0xc248` | `0x06ae` | `0x0350` | `0x3f` | `0x00c4fa9c` |
| Launch/pre-runway | `0xcfa4` | `0x0272` | `0x0350` | `0x3f` | `0x00c4f9c0` |
| Large cue | `0xd488` | `0x28f8` | `0x017d` | `0x3f` | `0x00c4f584` |

The WAVs are for reference listening and test comparison only. New game audio
should be authored separately, using these as timing/character references.

## Graphics Reference

Use FS-UAE screenshots for visual comparison rather than importing original
sprites. The repeatable emulator config already writes screenshots to `/tmp`:

```sh
fs-uae dogfight-fsuae-observation.fs-uae
```

After capturing frames in FS-UAE, rerun the extractor to copy matching PNGs into
the ignored local reference directory. Sprite/background bitplanes are still a
reverse-engineering target; no committed pipeline currently reconstructs them.

## Clean-Room Replacement Assets

Bundled prototype assets are generated separately and do not reuse the original
sample bytes. Regenerate them from the repository root with:

```sh
python3 tools/generate_cleanroom_assets.py
```

This writes procedural 16-bit 22,050 Hz mono replacement WAV files into
`PhysicsPrototype/Sources/DogfightMacShell/Resources/Audio/`. The generator uses
the recovered original roles and approximate durations as reference only:

- `dfx_engine_loop.wav` / `dfx_engine_0..3.wav`: seamless loopable biplane prop engine hums with 4 distinct per-player harmonic timbres (stereo-panned `AVAudioEngine` channels pitch-tracked to `0x27c - (speed >> 1)`).
- `dfx_launch.wav`: runway/pre-launch arming cue.
- `dfx_shot.wav`: projectile fire cue.
- `dfx_recovery.wav`: stall/recovery sputter cue (engine cuts silent in stall).
- `dfx_engine_restart.wav`: engine-catch cue on recovery exit.
- `dfx_crash.wav`: crash/explosion cue.
- `dfx_hangar_clang.wav`: metallic hangar-impact crunch cue.
- `dfx_midair_crunch.wav`: heavy double-boom mid-air collision cue.
- `dfx_last_life.wav`: tense two-note sting when dropping to 1 life.
- `dfx_cue.wav`: start and `GAME OVER` winner fanfare cue.

The Mac shell also uses clean-room vector drawing for the biplanes, projectiles,
terrain, clouds, and explosion feedback rather than importing original sprites.