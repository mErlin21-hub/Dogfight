# Dogfight Original Parity Spec

This file tracks the behavior we are trying to match from the original Amiga game before adding modern variants. The remake must recreate behavior, timing, layout, and readability with original code and original assets.

## Reference Workflow

1. Run `dogfight-fsuae-observation.fs-uae` in FS-UAE for live reference.
2. Capture or manually record one behavior at a time: setup, runway, takeoff, stall, recovery, firing, death, life loss, match end.
3. Extract constants from the recovered/decompiled material only as measurements. Do not copy code, sprites, sounds, or text into the remake.
4. Add or update a deterministic Swift check before tuning a behavior by feel.
5. Tune the Swift prototype against the emulator until the reference behavior is close.

## Parity Priorities

1. Four visible player slots.
2. F1-F4 slot selection, including an inactive slot equivalent to "Out to Lunch".
3. F5 starts the match.
4. P pauses and Q quits during play.
5. Each active player starts on a runway with 10 lives.
6. Fire accelerates the biplane down the runway before flight.
7. Takeoff requires enough runway speed plus rotation input.
8. Low-speed aggressive climb stalls the engine.
9. Stall recovery requires pointing the nose down and regaining speed.
10. Guns are the only weapon; one hit costs one life.
11. The last active player with lives remaining wins.
12. The camera shows the whole arena at all times.

## Current Swift Parity State

- Fixed simulation step is 50 fps in the Mac shell.
- `FlightModelOriginal` captures the recovered fixed-point original model as a separate reference implementation.
- `CombatPlanePhase` now models `runway`, `flying`, `recovery`, `dead`, and `eliminated`.
- Shell-spawned planes now carry `FlightOriginalState` and step through `FlightModelOriginal` instead of the invented continuous model.
- Runway fire accelerates by `+0x0005` speed per 50 Hz tick instead of shooting.
- A runway plane switches into the active flight handler as soon as rotation input is held; if speed is still below `0x0180`, the original code enters recovery/stall rather than staying on the runway.
- Plane init first installs the recovered `0x00c4f994` pre-launch gate. The first fire/control frame arms runway acceleration and resets speed; acceleration begins on the next `0x00c4f9e2` tick and does not require fire to stay held.
- Render angle now comes from the recovered heading vector table. The earlier linear byte-to-angle mapping was wrong for most headings, including `0x60`, which moves right in the original but rendered left in Swift.
- Heading updates now preserve recovered unsigned-byte wrapping in both turn directions; left turns can cross `0x00` into the downward heading buckets needed for stall recovery.
- Runway starts now use the recovered `0x00c4f8d0` spawn table: X `0x4300`, `0x7e80`, `0x9700`, `0xd280` and headings `0x68`, `0x08`, `0x68`, `0x08`.
- Original X/Y integration follows `0x00c4fc4e` and does not wrap X in the physics state.
- Horizontal wrap is a projection/render concern: off-edge original X values reappear on the opposite side, while the fixed-point physics state remains unwrapped.
- The top edge does not wrap. At `0x00c4fa80`, `y < 0x1600` forces speed to `0x0180`, clears vertical velocity, and enters recovery.
- In-flight original planes now spawn projectiles from the recovered `0x00c4fc94` shot path: cooldown `0x20`, speed scalar `0x0400`, and nose offset scalar `0x00c0`.
- Each original plane is limited to the recovered two active projectile slots.
- Original exploding planes continue through the recovered explosion counter before returning to runway and consuming a life.
- Match default is lives-elimination.
- Mac shell starts on a setup screen and uses F1-F4 assignment cycling, F5, P, Cmd+Q, and Esc controls.
- Setup assignments route to four distinct keyboard layouts or stable connected `GameController` identities, and duplicate sources cannot be assigned to multiple seats.
- HUD uses large bottom life counters rather than score chips.
- Shell renderer uses whole-arena framing, runway bays, sky, terrain, clouds, and tiny color-coded planes.

## Measurement Table

| Behavior | Original Evidence | Swift Starting Point | Status |
| --- | --- | --- | --- |
| Frame cadence | Manual says 50 frames per second | `1.0 / 50.0` fixed shell step | Implemented |
| Lives | Manual and emulator HUD show 10 | `CombatConfig.startingLives = 10` | Implemented |
| Victory | Manual says last player left alive wins | `VictoryMode.livesElimination` | Implemented |
| World X range | Recovered wrap at `0x00c4f682` / `0x00c4f69a` | `0x3700..<0xDF00` (span `0xA800 = 336 * 128`) | Implemented in `FlightModelOriginal` |
| Horizontal edge wrap | Sprite commit wrap at `0x00c4f66a` | `wrapWorldX` applied after each original step | Implemented in `FlightModelOriginal` & `CombatModel` |
| Runway spawn table | Recovered init at `0x00c4f8d0` | four exact X/heading pairs | Implemented in `FlightModelOriginal.runwayState` |
| World Y range | Recovered model fields | `0x1200...0x8600` | Implemented in `FlightModelOriginal` |
| Heading | Recovered heading byte/table | 12 vectors, 16 ticks per direction | Implemented in `FlightModelOriginal` |
| Turn input | Recovered handler output | `-4`, `0`, `+4` | Implemented in `FlightModelOriginal` |
| Pre-launch gate | Recovered handler at `0x00c4f994` | fire/control arms runway acceleration and resets speed | Implemented in `FlightModelOriginal` |
| Runway acceleration | Recovered runway update | `speed += 0x0005`, capped at `0x0300` | Implemented in `FlightModelOriginal` |
| Runway-to-flight branch | Recovered branch at `0x00c4f9e2` | turn input switches handler; low speed then enters recovery | Implemented with departure speed capped at `0x0180` to remove wait/resize advantage |
| Flight speed deltas | Recovered table at `0x00c502f2` | `[0,0,-1,-3,-1,0,0,0,1,3,1,0]` | Implemented in `FlightModelOriginal` |
| Stall/recovery entry | Recovered branch | `y < 0x1600` or `speed < 0x0180` enters recovery | Implemented in `FlightModelOriginal` |
| Top edge | Recovered branch at `0x00c4fa80` | no wrap; force speed `0x0180`, clear `vy`, enter recovery | Implemented in `FlightModelOriginal` |
| Recovery exit | Recovered branch | heading index `9` and `vy * 2 >= 0x0180` | Implemented in `FlightModelOriginal` |
| Projectile spawn/lifecycle | Recovered shot path `0x00c4fc94`–`0x00c4fd5a` & loop `0x00c4f710` | two slots per plane, cooldown `0x20`, speed `0x0400`, unshifted nose `0x00c0 * dx/dy`, non-wrapping edge cleanup `[1..0xA77F] × [0..0x6F7F]` | Implemented via `CombatBullet.originalProjectile` & `stepProjectile` |
| Environment / hangar collision | `CLXCON = 0x0410` (Bitplane 5 only); 3 hangars at `0x00c4ec3c`–`0x00c4ec9e` | Bitplane 5 hangars (`0..15`, `152..183`, `320..335`, `y = 222..237`) trigger per-player Playfield 1 collision bit; hills/clouds/stars do not collide | Implemented via `overlapsHangar` & `collisionWord(playerID:)` |
| Plane collisions | Original sprite-vs-sprite `CLXDAT` masks | airborne plane overlap destroys both; no score for mutual collision | Implemented with wrap-aware circular bounds; runway planes excluded |
| Explosion timing | Recovered crash path at `0x00c4fb44` | 5 × 16 ticks (`1.60 s`) before runway return; flashes recovered `$000`/`$fe0`/`$f10` palette | Implemented for original-flight planes |
| Presentation | Measured FS-UAE v1.2B capture (`dogfight-fsuae-cgevent-space.png`) | credited title stage, 26 copper sky bands (`#000000`→`#0000f5`→`#4ca7f8`), 64 upper-sky stars, leftward mid-sky clouds (`y = 0.28..0.52`), 3 gameplay hangars, `#75fb4c` ground, all 4 RGBA plane sprites (`plane_0..3.png`) with unified Blue/Orange/Green/Purple palette, `;; PAUSED ;;` and `GAME OVER` / `PLAYER X IS THE WINNER` / `IT'S A DRAW` overlays | Implemented with clean-room replacement assets |
| HUD | Recovered `0x00c4f7f2` offsets on 336 px screen | bottom counters aligned at `0.095, 0.381, 0.619, 0.905` on `#75fb4c` strip (lives in parity mode; kills in Kill/Time Limit modes) | Implemented |
| Sound effects | Recovered Paula lengths/periods + `0x00c4fc5e` engine pitch formula (`period = 0x27c - (speed >> 1)`) | 4 speed-pitched engine channels (muted in prelaunch/stall/crash/pause), polyphonic SFX mixing, winner fanfare (`0x00c4f584`), toolbar Mute toggle; shot `~0.51 s`, launch `~0.30 s`, recovery `~0.82 s`, restart `~0.42 s`, crash `~1.78 s`, cue `~2.25 s` | Implemented via `AVAudioEngine` + generated 16-bit 22,050 Hz mono replacements |
| Title/setup | Runtime title draw + assignment table | Space advances credited title; F1-F4 cycle real keyboard/controller sources; `M` cycles Victory Mode (`10 LIVES (PARITY)`, `10 KILLS`, `3 MIN TIME`); F5 starts | Implemented for macOS keyboard/controllers/inactive slots |

## Next Parity Gaps

1. Run a live FS-UAE v1.2B side-by-side timing & win/pause/quit session (Run 003) once `fs-uae` is reinstalled locally.
2. Complete physical two-player tuning and four-controller stress passes on the packaged macOS app (Sprint 3).
3. Audit non-projectile crash life-decrement edge cases around `+0x28`.
4. Commit and package Option A changes (`v0.2.12`) after playtesting.