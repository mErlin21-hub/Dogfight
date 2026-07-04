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
- Runway starts now use the recovered `0x00c4f8d0` spawn table: X `0x4300`, `0x7e80`, `0x9700`, `0xd280` and headings `0x68`, `0x08`, `0x68`, `0x08`.
- Original X/Y integration follows `0x00c4fc4e` and does not wrap X in the physics state.
- Horizontal wrap is a projection/render concern: off-edge original X values reappear on the opposite side, while the fixed-point physics state remains unwrapped.
- The top edge does not wrap. At `0x00c4fa80`, `y < 0x1600` forces speed to `0x0180`, clears vertical velocity, and enters recovery.
- In-flight original planes now spawn projectiles from the recovered `0x00c4fc94` shot path: cooldown `0x20`, speed scalar `0x0400`, and nose offset scalar `0x00c0`.
- Original exploding planes continue through the recovered explosion counter before returning to runway and consuming a life.
- Match default is lives-elimination.
- Mac shell starts on a setup screen and uses F1-F4 assignment cycling, F5, P, Q, and Esc parity controls.
- HUD uses large bottom life counters rather than score chips.
- Shell renderer uses whole-arena framing, runway bays, sky, terrain, clouds, and tiny color-coded planes.

## Measurement Table

| Behavior | Original Evidence | Swift Starting Point | Status |
| --- | --- | --- | --- |
| Frame cadence | Manual says 50 frames per second | `1.0 / 50.0` fixed shell step | Implemented |
| Lives | Manual and emulator HUD show 10 | `CombatConfig.startingLives = 10` | Implemented |
| Victory | Manual says last player left alive wins | `VictoryMode.livesElimination` | Implemented |
| World X range | Recovered offsets/spawns | base `0x3700`, spawn max `0xd280`, no physics X wrap | Implemented in `FlightModelOriginal` |
| Horizontal edge wrap | Original integration plus screen behavior | physics X remains unwrapped; projection wraps off-edge X | Implemented in `FlightModelOriginal.toFlightState` |
| Runway spawn table | Recovered init at `0x00c4f8d0` | four exact X/heading pairs | Implemented in `FlightModelOriginal.runwayState` |
| World Y range | Recovered model fields | `0x1200...0x8600` | Implemented in `FlightModelOriginal` |
| Heading | Recovered heading byte/table | 12 vectors, 16 ticks per direction | Implemented in `FlightModelOriginal` |
| Turn input | Recovered handler output | `-4`, `0`, `+4` | Implemented in `FlightModelOriginal` |
| Pre-launch gate | Recovered handler at `0x00c4f994` | fire/control arms runway acceleration and resets speed | Implemented in `FlightModelOriginal` |
| Runway acceleration | Recovered runway update | `speed += 0x0005`, capped at `0x0300` | Implemented in `FlightModelOriginal` |
| Runway-to-flight branch | Recovered branch at `0x00c4f9e2` | turn input switches handler; low speed then enters recovery | Implemented in `FlightModelOriginal` |
| Flight speed deltas | Recovered table at `0x00c502f2` | `[0,0,-1,-3,-1,0,0,0,1,3,1,0]` | Implemented in `FlightModelOriginal` |
| Stall/recovery entry | Recovered branch | `y < 0x1600` or `speed < 0x0180` enters recovery | Implemented in `FlightModelOriginal` |
| Top edge | Recovered branch at `0x00c4fa80` | no wrap; force speed `0x0180`, clear `vy`, enter recovery | Implemented in `FlightModelOriginal` |
| Recovery exit | Recovered branch | heading index `9` and `vy * 2 >= 0x0180` | Implemented in `FlightModelOriginal` |
| Projectile spawn | Recovered shot path at `0x00c4fc94` | cooldown `0x20`, speed scalar `0x0400`, nose scalar `0x00c0` | Implemented for original-flight planes |
| Explosion timing | Recovered crash path at `0x00c4fb44` | heading/countdown state machine before runway return | Implemented for original-flight planes |
| HUD | Emulator shows bottom life counters | large bottom counters | Implemented |
| Setup | Runtime assignment table + emulator/manual F1-F4/F5 flow | F1-F4 cycle labels, F5 start | Implemented for keyboard shell labels/inactive slots |

## Next Parity Gaps

1. Continue translating from `reverse-engineering/runtime-functions.md` before changing gameplay code.
2. Compare corrected `FlightModelOriginal` takeoff, stall, projectile, and explosion timing against FS-UAE footage, then adjust only coordinate mapping or shell input semantics unless the extraction is proven wrong.
3. Add original projectile slot/lifetime/collision layout rather than the current Swift bullet lifetime and circular hit radius.
4. Add visible explosion/death feedback from the recovered crash path.
5. Map each original assignment handler to real local keyboard/controller inputs instead of shell-only labels.
6. Tune cloud placement/motion and arena proportions against captures.