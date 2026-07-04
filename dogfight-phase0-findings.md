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

## Earlier blockers (now resolved)

- The first deep pass initially failed due to missing local tool dependencies (`amitools` + `machine68k`).
- After installing the missing pieces, the hunk structure and loader stub disassembly became reproducible in this environment.
- `strings` on the raw executable still does not surface gameplay tuning directly, because the useful code/data is behind runtime unpack + relocation.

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

## Depacker fingerprint and reproducibility

- The unpacker grammar matches a PowerPacker-style family fingerprint (PP20/PX20-like token grammar): backward bitstream decode, literal vs backreference split, and length class table `09 0a 0b 0b`.
- Re-implementing the depacker only became exact once memory layout behavior was modeled correctly:
  - out-of-range backreferences in the decode loop resolve against bytes at the start of the packed stream region.
- Verified stable hashes:
  - executable SHA-256: `dbe99fd5363b920ff3ea4191a07d4a7e05269aebbdf56376c12cb552eb9ff2b7`
  - decoded payload SHA-256: `d6e78975fbe8957e2a7208961ee604161529e31d112406e1f8d8ebce82268b73`
- Despite the PP-like grammar, the decoded payload still does not expose standard wrappers (`PP20`, `XPKF`, `FORM`, `ILBM`, `8SVX`, `HUNK`, `RNC`, `PK`) in a straightforward way.

## Runtime memory extraction breakthrough

- Using FS-UAE console debugger path (`console_debugger=1`, manual `Cmd+D`), we dumped live RAM segments:
  - `/tmp/dogfight-ram-000000-100000.bin`
  - `/tmp/dogfight-ram-100000-100000.bin`
  - `/tmp/dogfight-ram-00c00000-080000.bin`
- In slow RAM, the loader stub jump target is patched to a real runtime entrypoint:
  - `0x00c4e838`
- Carved runtime block:
  - `/tmp/dogfight-runtime-region.bin`
  - runtime range `0x00c4e830 .. 0x00c5034c`
  - size `0x1b1c` (6940 bytes)
- This recovered live code/data with clear game strings, proving we are no longer limited to opaque packed blobs.

## Recovered runtime strings (live memory)

- `VER: Dogfight_Simulator 1.2b (12-12-94)`
- Control assignment labels:
  - `FIRST JOYSTICK`
  - `SECOND JOYSTICK`
  - `KEYS <SHIFT=Z=X>`
  - `CURSOR KEYS`
  - `THIRD JOYSTICK`
  - `FOURTH JOYSTICK`
  - `OUT TO LUNCH`
- Setup text:
  - `PRESS F5 TO START`
  - `OR ESC TO QUIT`
- Gameplay/end text:
  - `;; PAUSED ;;`
  - `GAME OVER`
  - `PLAYER x`
  - `IS THE WINNER`
  - `IT[S A DRAW`

## Runtime function map (high-signal)

- `0x00c4e838`: runtime bootstrap + `graphics.library` setup.
- `0x00c4e8c8`: top-level init path; calls display/object setup.
- `0x00c4eed8`: title/credits text draw sequence.
- `0x00c4eff0`: setup/menu loop rendering + setup input polling path.
- `0x00c4f216` / `0x00c4f234`: slot assignment cycling/render update.
- `0x00c4f2b8`: gameplay loop.
- `0x00c4f4ea`: game-over/winner messaging path.
- `0x00c4f862`: pause wait loop.
- `0x00c4ff2a`: descriptor commit to hardware registers.

## Setup input mapping recovered from runtime

- Setup loop at `0x00c4f0f0` reads per-key flags and debounces transitions:
  - `0xc5064e` -> cycle slot 1 assignment
  - `0xc5064f` -> cycle slot 2 assignment
  - `0xc50650` -> cycle slot 3 assignment
  - `0xc50651` -> cycle slot 4 assignment
  - `0xc50652` -> start match (F5 path)
  - `0xc50643` -> setup exit path (Esc path)
- Assignment table at `0xc50262` pairs label + handler pointer:
  - `FIRST JOYSTICK` -> `0x00c4fd6a`
  - `SECOND JOYSTICK` -> `0x00c4fd84`
  - `KEYS <SHIFT=Z=X>` -> `0x00c4fdc2`
  - `CURSOR KEYS` -> `0x00c4fde6`
  - `THIRD JOYSTICK` -> `0x00c4fe0a`
  - `FOURTH JOYSTICK` -> `0x00c4fe22`
  - `OUT TO LUNCH` -> `0x00c4fd5c`

## Gameplay pause/quit path recovered

- Main game loop (`0x00c4f2b8`) checks:
  - `0xc50617` -> pause trigger; calls `0x00c4f862` (`;; PAUSED ;;` flow)
  - `0xc5060e` -> quit/exit condition path
- This matches the original manual semantics (`P` pause, `Q` quit).

## Flight physics recovered from runtime code (1:1 anchors)

- Core per-plane state/update functions:
  - init/respawn setup: `0x00c4f8d0`
  - pre-launch gate + launch transition: `0x00c4f994`
  - active flight update and stall trigger path: `0x00c4f9e2` + `0x00c4fa28`
  - stall/dive recovery update: `0x00c4fac4`
  - crash/explosion + respawn cycle: `0x00c4fb44` -> `0x00c4f8d0`
  - angle update from turn input: `0x00c4fbf2`
  - velocity vector from speed+angle: `0x00c4fc22`
  - position integration: `0x00c4fc4e`
  - collision/ground check gate: `0x00c4fc74`
  - shot spawn / projectile seed from nose vector: `0x00c4fc94`
- Input handler writes to physics controls (`turn`, `fire`) via assignment table handlers:
  - `FIRST JOYSTICK` -> `0x00c4fd6a`
  - `SECOND JOYSTICK` -> `0x00c4fd84`
  - `KEYS <SHIFT=Z=X>` -> `0x00c4fdc2`
  - `CURSOR KEYS` -> `0x00c4fde6`
  - `THIRD JOYSTICK` -> `0x00c4fe0a`
  - `FOURTH JOYSTICK` -> `0x00c4fe22`
  - `OUT TO LUNCH` -> `0x00c4fd5c`

### Fixed-point/threshold constants extracted

- Speed cap in flight: `speed <= 0x0300` (`0x00c4f9f0`, `0x00c4fa40`)
- Takeoff/transition floor clamp: `speed = 0x0180` in low-altitude transition (`0x00c4fa80`)
- Launch acceleration step: `speed += 0x0005` (`0x00c4f9ea`)
- Ground/low-altitude threshold: `y <= 0x8600` in collision gate (`0x00c4fc82`)
- Vertical world limit for projectile/position checks: compare against `0x6f80` (`0x00c4fd20`)
- Horizontal world/base offset used in projectile seed: `x - 0x3700` (`0x00c4fd02`)
- Vertical world/base offset used in projectile seed: `y - 0x1200` (`0x00c4fd16`)

### Angle and thrust model

- `turn_input` is byte at offset `+0x2a` in plane state:
  - neutral `0x00`
  - one direction `0xfc` (-4)
  - opposite direction `0x04` (+4)
- Angle byte at `+0x29` updated by `angle += turn_input` (`0x00c4fbf2`), with wrap adjustment around nibbles.
- Heading lookup table (`0x00c502c2`) is 12 directional `(dx, dy)` signed pairs:
  - `(-8,0), (-7,-4), (-4,-7), (0,-8), (4,-7), (7,-4), (8,0), (7,4), (4,7), (0,8), (-4,7), (-7,4)`
- Velocity computation (`0x00c4fc22`):
  - `vx = (speed * dx) >> 4`
  - `vy = (speed * dy) >> 4`
- Position integration (`0x00c4fc4e`):
  - `x += vx`
  - `y += vy`

### Stall/recovery state behavior

- When maneuvering in active flight, a turn-rate-dependent speed delta table at `0x00c502f2` is applied:
  - signed sequence: `0,0,-1,-3,-1,0,0,0,1,3,1,0`
- Crash/stall transition trigger uses mask gate + altitude check (`0x00c4fc74`) and switches handler to `0x00c4fb44`.
- Recovery path (`0x00c4fac4`) applies gravity-like accumulation via `+0x24` and transitions back when heading/vertical criteria are met.

## Working interpretation

- This is a native 68k game with a tiny on-disk loader plus packed/relocated runtime content.
- We now have three validated layers:
  1. on-disk hunk metadata and loader stub
  2. reproducible first-stage decode output
  3. live runtime code/data recovered from emulator memory after loader handoff
- The recovered runtime region already exposes concrete setup/menu, assignment, pause, and match-end control flow anchors, which is enough to drive behavior parity work with much less guesswork.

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
5. Continue structured runtime reverse-engineering (pseudo-C function outlines + call graph labels) to map launch/takeoff/stall/life decrement logic with exact variable ownership.

## Live emulator validation checklist

1. Confirm setup flow: F1-F4 assign each slot, "Out to Lunch" leaves slot inactive, F5 starts match.
2. Confirm launch model: fire input starts runway acceleration, no immediate lift before speed builds.
3. Confirm takeoff threshold: near runway end, rotate left/right should allow liftoff.
4. Confirm stall behavior: climb too aggressively at low speed should cut engine.
5. Confirm stall recovery: nose straight down regains speed and restarts engine.
6. Confirm round rule: each player starts at 10 lives, last surviving player wins.
7. Confirm utility keys: `P` pause and `Q` quit work during gameplay.
