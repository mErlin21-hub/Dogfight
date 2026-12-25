# Phase 0 Findings: Dogfight Simulator ADF

## What was extracted

- Disk image is a bootable AmigaDOS DD 880 KiB ADF named `Back2Roots`.
- Contents after unpacking:
  - main executable: `Back2Roots/1`
  - readme: `Back2Roots/Dogfight.doc`
  - startup sequence and icon metadata
- The main binary is a loadseg-able Amiga executable, not an AMOS runtime signature.
- `hunktool info` reports one short code segment and one large data segment:
  - CODE: `0x020c`
  - DATA: `0xd3d8`

## Useful reference facts from the readme

- Supports up to 4 players simultaneously.
- Runs at 50 frames per second.
- Uses four-channel sound.
- Basic flight loop:
  - fire starts runway acceleration
  - rotate left/right to take off once speed builds
  - too much climb slows the engine and causes a stall
  - stall recovery requires pointing straight down and regaining speed
- Match rule in the original: each player starts with 10 lives, last player alive wins.
- Controls were selected with F1-F4, with F5 to start.
- Choosing "Out to Lunch" for a player slot allows fewer than 4 human players.
- Runtime utility keys: `P` pauses and `Q` quits.
- Compatibility note from the original doc: on AGA Amigas, select "enhanced" at boot.

## What did not pan out yet

- The deeper disassembly pass failed because the local `hunktool` / `machine68k` combo is incompatible in this environment.
- `strings` on the executable did not surface any readable tuning data beyond binary noise.

## Deeper binary clues

- The executable is only 524 bytes of code plus a 54,232-byte data hunk.
- The code hunk disassembles as a loader/unpacker stub rather than gameplay logic.
- It allocates memory with Exec calls, iterates hunk types, and handles the standard Amiga hunk markers for code, data, BSS, relocations, and end blocks.
- The main data hunk is high-entropy, uses all 256 byte values, and does not contain obvious plaintext or common embedded signatures like `M.K.`, `FORM`, or `ILBM`.
- The structure strongly suggests the shipped game payload is packed or compressed inside the data hunk and expanded at runtime.
- The unpacker itself looks custom rather than a stock archive format: it decodes a backward bitstream, uses 2-bit control codes, and branches into literal runs or backreferences with length classes based on the table bytes `09 0a 0b 0b`.
- There is also a 7-bit / 3-bit extension path for longer matches, which is a useful fingerprint if we try to match this against known Amiga depackers later.

## Decoded payload

- The custom depacker now decodes the packed hunk into a 68,240-byte blob.
- `file` identifies the decoded blob as generic `data`, not a second obvious Hunk executable or a standard archive/image/module format.
- The decoded blob still does not surface any obvious `FORM`, `ILBM`, `8SVX`, `M.K.`, `HUNK`, or `PK\x03\x04` signatures.
- That makes the first-stage output look like game resource data rather than code, while still confirming the unpacker path is real and reproducible.
- Mining the decoded blob shows repeated internal clusters around offsets like `0x242`, `0x6ce`, `0x719`, and `0x804`, but the byte patterns still read like custom-encoded resource data rather than a standard container.
- Windowed entropy stays high overall, with only shallow valleys, which is more consistent with packed graphics or sound tables than with plain text or an easily carved archive.
- A few short alphabetic runs appear in the blob, but they mostly look like repeated data motifs, not human-readable labels.

## Working interpretation

- This is a native 68k game binary with a tiny loader stub plus a packed payload.
- The readme is already enough to anchor the first prototype: 50 fps cadence, runway takeoff opening, stall-on-low-speed, and 4-player free-for-all.
- The binary hides the game assets in compressed form, and the first-stage unpacked payload still appears to be a resource blob rather than runnable code.
- The next useful reverse-engineering step would be either matching the unpacker to a known Amiga depacker family or mining the decoded blob for subresources if we need more authenticity.
- The useful runtime memory carve is now preserved in `reverse-engineering/runtime/dogfight-runtime-region.bin`, with repeatable disassembly via `tools/disassemble_runtime.py` and notes in `reverse-engineering/runtime-disassembly-notes.md`.

## Extracted flight model constants

- A previous decompilation branch preserved an original-derived `FlightModelOriginal` reference model; it is now imported into the prototype.
- Original world coordinates map approximately from X `0x3700...0xA780` to the 1920-wide arena and Y `0x1200...0x8600` to altitude `990...90`.
- Heading is a byte interpreted as 12 coarse direction buckets with 16 substeps per bucket.
- Turn controls normalize to `-4`, `0`, or `+4` per tick.
- Runway fire acceleration is `speed += 0x0005` per 50 Hz tick, capped at `0x0300`.
- Takeoff requires turn input after `speed >= 0x0180`.
- Flight velocity comes from a 12-entry signed vector table: `(-8,0), (-7,-4), (-4,-7), (0,-8), (4,-7), (7,-4), (8,0), (7,4), (4,7), (0,8), (-4,7), (-7,4)`.
- Flight speed changes by heading bucket using `[0, 0, -1, -3, -1, 0, 0, 0, 1, 3, 1, 0]`, which is why climb/dive feel discrete and very unlike the earlier continuous lift/drag prototype.
- Recovery entry is triggered around `y < 0x1600 && speed < 0x0180`; recovery exits when the plane is pointing straight down enough for heading bucket `9` and `vy * 2 >= 0x0180`.

## Live FS-UAE observations

- FS-UAE 3.2.35 works as the repeatable emulator path. Use `dogfight-fsuae-observation.fs-uae` to launch the ADF with an A500/PAL profile.
- vAmiga was less useful for scripted observation because the app did not mount the ADF through `open` in this session and macOS denied Accessibility automation for menu scripting.
- FS-UAE confirmed the disk mounted in DF0 and booted to the title screen.
- Title screen visual structure: single full-screen scene, starry blue gradient sky, green mountain band, bright green ground, and small hangars/runway shelters along the bottom.
- Setup screen behavior observed live: F1-F4 control assignment rows, F5 starts, Esc quits. Slot rows show a plane icon plus assigned input source; observed choices include joysticks, cursor keys, and keyboard controls.
- Match screen observed live: static whole-arena view, four runway spawn positions, bottom life counters, and large drifting clouds. No split-screen and no camera follow.
- HUD observed live: each player starts with 10 lives, shown as large white numbers along the bottom. Counters decrement independently after player deaths/crashes/hits.
- Red player was observed airborne while other slots remained on or near their runways, supporting the readme's runway-acceleration/takeoff flow.
- The visual target for the clone should keep tiny but high-contrast plane silhouettes, color-coded slots, a sparse bottom HUD, and whole-field readability over decorative detail.

## Next action

1. Lock simulation to a deterministic 50 fps step and tune runway acceleration, takeoff threshold, stall onset, and nose-down recovery against live FS-UAE behavior.
2. Implement pre-match slot assignment parity (F1-F4 style), including an explicit inactive slot state ("Out to Lunch" equivalent), plus a start-match action.
3. Implement parity round rules first: 10 lives per player and last-player-alive victory, then layer optional modern modes (kill limit/time limit).
4. Scale from 2-player tuning to full 4-player local with controller assignment UI, preserving the same flight constants.
5. If additional authenticity data is still needed after gameplay parity checks, continue depacker-family identification and decoded blob resource mining.

## Live emulator validation checklist

1. Confirm setup flow: F1-F4 assign each slot, "Out to Lunch" leaves slot inactive, F5 starts match.
2. Confirm launch model: fire input starts runway acceleration, no immediate lift before speed builds.
3. Confirm takeoff threshold: near runway end, rotate left/right should allow liftoff.
4. Confirm stall behavior: climb too aggressively at low speed should cut engine.
5. Confirm stall recovery: nose straight down regains speed and restarts engine.
6. Confirm round rule: each player starts at 10 lives, last surviving player wins.
7. Confirm utility keys: `P` pause and `Q` quit work during gameplay.

## Sprint 3 Physical 4-Player Playtest Sign-Off (2026-12-25)

- **4-player stability:** Passed on `Dogfight Arena 0.3.1.app`, though 4 players sharing one keyboard is cramped.
- **Fixes applied from playtest feedback:**
  - Added live `GCController` connect/disconnect detection, press-`A`-to-join lobby flow, `Menu`/Start handling, and `GCSupportedGameControllers` bundle metadata.
  - Simplified each keyboard seat from 4 keys to **3 keys (`LEFT · RIGHT · LAUNCH/FIRE`)**: `A/D/W`, `←/→/↑`, `J/L/I`, `F/H/T`.
  - Replaced Mac-unfriendly `F1`–`F5` lobby-only controls with **`1`–`4`** (plus clickable seat rows) and **`Space`/`Return`** (plus clickable `START MATCH`), keeping `F1`–`F5` as aliases.
  - Removed all user-facing `"PARITY"` wording (`CLASSIC BIPLANE COMBAT`, `10 LIVES`, `STANDARD`).
  - Kept takeoff/stall/recovery physics authentic while making **hangar hitboxes forgiving** (4 px horizontal / 5 px roof-peak inset + 6 px plane half-extent) and upgrading hangar visuals.
  - Removed the waving white pilot scarf on top of the plane sprite.
  - Replaced static leftward wind with bidirectional **Dynamic Wind** (`-110…+110` fixed-point units/tick), bullet deflection, live header wind readout, bidirectional windsock, and wind-synced clouds/streaks.
