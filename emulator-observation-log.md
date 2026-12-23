# Emulator Observation Log (FS-UAE / vAmiga)

Use one block per run and keep values approximate but consistent.

## Run 001 - FS-UAE live observation
- Date: 2026-07-04
- Emulator config snapshot: FS-UAE 3.2.35, A500 profile, PAL 50 Hz, DF0 mounted to `Dogfight_Simulator_v1.2B_1994_Rhodes_Dan_FW.adf`, windowed 960x720. Repeatable config: `dogfight-fsuae-observation.fs-uae`.
- Players active: 4 slots visible. Setup screen observed with green, red, yellow, and white plane icons. Runtime capture showed all four slots spawned on separate runway bays.
- Seat setup flow notes: title screen advances to a setup screen. F1-F4 cycle each slot's control source. Observed labels include first joystick, second joystick, cursor keys, and keyboard controls using Shift/Z/X. F5 starts, Esc quits from setup. The original doc additionally confirms an inactive slot option for fewer than four players.
- Takeoff window (s): red player lifted off between the early runway frame and the later gameplay frame. Approximate takeoff from start is under 15 seconds with a human player. Other inactive/uncontrolled planes remain on runway and continue to count down lives if they crash or are eliminated.
- Stall trigger notes: not directly measured in this run. Original doc states shallow climb is needed after takeoff, aggressive low-speed climb stalls the engine, and recovery requires pointing straight down until enough speed is regained.
- Recovery time (s): not directly measured in this run.
- Respawn delay feel (short/medium/long): not directly measured. Life counters visibly decrement after deaths; red slot changed from 10 to 09 by the airborne frame, then 07, then 06, indicating repeated deaths/crashes or hits are reflected immediately in the HUD.
- Life countdown verified (Y/N): Y. Runtime frames show per-player bottom counters starting at 10 and decrementing independently.
- Last-player-alive outcome verified (Y/N): N. Manual confirms last player left alive wins; run was stopped before match end.
- Utility keys verified (P pause / Q quit): N. Manual confirms P pauses and Q quits during gameplay; not verified live in this capture pass.
- Visual design observations: static single-screen arena; dark-to-light blue horizontal sky gradient; star field at top; green mountain band just above the ground; bright green ground/runway baseline; small hangar/runway spawn bays at left, center, and right; large white clouds drift across the sky as readable moving clutter/obstacles or visual tension; no camera follow or split-screen.
- HUD observations: no complex chrome. Each player has a large white numeric life counter at the bottom aligned under their approximate spawn/slot area. Player identity is primarily color/icon based.
- Plane readability observations: biplanes are tiny, high-contrast, and color-coded. In flight, the red plane reads clearly at mid-screen against the blue sky. Small white pixels on the plane help orientation.
- Mismatch vs prototype: current prototype already has altitude clamping, bullets, lives, respawn/match code, and a SwiftUI shell, but original parity should prioritize runway starts, bottom life counters, last-player-alive default, setup slot cycling, and a static whole-arena camera before modern kill-limit/time-limit variants.
- Follow-up tuning action: tune first against runway acceleration, takeoff threshold, climb/stall/recovery, and life-elimination flow at 50 fps. Use the FS-UAE config for repeatable visual checks; use manual input for gameplay until macOS Accessibility permits scripted key injection.

## Run 002 - Capture & 68k Runtime Timing Audit (local v1.2B evidence)
- Date: 2026-12-23
- Emulator config snapshot: Offline measurement pass using preserved FS-UAE captures (`local-reference/original-assets/screenshots/dogfight-fsuae-cgevent-space.png` and `dogfight-fsuae-after-space.png`, 2144×1720 Retina window) and carved runtime block `reverse-engineering/runtime/dogfight-runtime-region.bin` (`fs-uae` binary is not currently installed locally).
- Players active: 4 slots visible on setup screen (F1–F4), green/red/yellow/white planes.
- Seat setup flow notes: title screen advances with Space to F1–F4 assignment; F5 starts; Esc quits.
- Takeoff window (s): exact 50 Hz calculation — prelaunch arms on first fire/control frame (1 tick), runway adds `+0x0005`/tick → reaches `0x0180` safe takeoff speed in 77 ticks (**`1.54 s`**, **`1.56 s`** incl. arm tick), reaches `0x0300` max speed in 154 ticks (**`3.08 s`**).
- Stall trigger notes: turning off runway below `0x0180` or climbing above ceiling `y < 0x1600` enters recovery immediately. Horizontal flight speed ranges from `1.5 px/tick` (`4.48 s` across 336 px) to `3.0 px/tick` (`2.24 s`). 360° turn = `192 / 4 = 48` ticks (**`0.96 s`**, `0.08 s` per 30° heading bucket).
- Recovery time (s): from ceiling hit (`vy = 0`) to exit (`heading == 9` and `vy * 2 >= 0x0180`, i.e. `vy >= 192`), `vy += 1`/tick takes **192 ticks (`3.84 s`)** and drops **`144.8 px`** out of `~216 px` sky height.
- Respawn delay feel (short/medium/long): explosion countdown = 5 cycles × 16 ticks (`0x7f` -= `8` until `< 0`, `counter = 4` -= `1` until `< 0`) = **80 ticks (`1.60 s`)**, matching recovered crash SFX duration (`1.78 s`).
- Projectile timing (50 Hz): shot cooldown `0x20` = 32 ticks (33 ticks / **`0.66 s`** between shots); bullet horizontal speed `4.0 px/tick` = **`200 px/s`** (`1.68 s` across 336 px); unshifted nose offset `0x00C0 * dx` = `12 px` ahead of plane center; bullets terminate on edges (`x <= 0`, `x >= 0xA780`, `y >= 0x6F80`) with **no horizontal wrap**.
- Life countdown verified (Y/N): Y (BCD `0x10` decremented via `sbcd`, rendered on Bitplane 2 row 240 at X=`16, 112, 192, 288`).
- Last-player-alive outcome verified (Y/N): N (live run pending `fs-uae` reinstall).
- Utility keys verified (P pause / Q quit): N (live run pending `fs-uae` reinstall).
- Visual measurements from `dogfight-fsuae-cgevent-space.png`:
  - 336×256 bitplane layout; green ground RGB `(117, 251, 76)` / `#75fb4c`.
  - 26 distinct copper sky bands measured from `#000000` through `#0000f5` to `#4ca7f8` (~5–6 Amiga rows per band).
  - 64 stars concentrated in upper ~23% (`y = 1..58 / 256`).
  - Hills span `y = 190..237` (48 rows, ~19% of screen height); non-colliding.
  - 3 solid hangars on Bitplane 5 at `y = 222..237`, `x = 0..15`, `152..183`, `320..335` (16×16 / 32×16 / 16×16).
  - Cloud drifts **leftward** (`-1 px` every `0x40` = 64 frames = `1.28 s`), `y = 80..135` (~`0.31..0.53`), non-colliding occlusion only.
- Mismatch vs prototype (fixed in this pass): `worldXMax` was `0xD280` instead of `0xDF00`; projectile nose offset was shifted `>> 4`; original projectiles wrapped horizontally; Bitplane-5 hangars were not solid; shell used 8 sky bands, rightward high clouds, dark green footer, and fixed 68×54 plane sprites instead of measured v1.2B proportions.
- Follow-up tuning action: reinstall `fs-uae` for live Run 003 side-by-side gameplay timing & win/pause/quit verification.

## Run 003
- Date:
- Emulator config snapshot:
- Players active:
- Seat setup flow notes:
- Takeoff window (s):
- Stall trigger notes:
- Recovery time (s):
- Respawn delay feel (short/medium/long):
- Life countdown verified (Y/N):
- Last-player-alive outcome verified (Y/N):
- Utility keys verified (P pause / Q quit):
- Mismatch vs prototype:
- Follow-up tuning action:
