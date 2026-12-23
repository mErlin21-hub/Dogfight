# Runtime Disassembly Notes

These notes summarize what was learned from the recovered live runtime block, not from a guessed physics model.

## Runtime Region

- File: `runtime/dogfight-runtime-region.bin`
- Base address: `0x00c4e830`
- End address: `0x00c5034c`
- Size: `0x1b1c` / `6940` bytes
- SHA-256: `a5cbeccc0a51de297df4679641c6f6c03a6400a9ff615886093ded4bfdc732f5`

The on-disk Amiga executable still matters for boot/depacking, but this runtime block is the useful gameplay reference.

## High-Signal Runtime Function Map

| Address | Meaning |
| --- | --- |
| `0x00c4e838` | Runtime bootstrap and graphics library setup. |
| `0x00c4e8c8` | Top-level init path; calls display/object setup. |
| `0x00c4e964` | Allocate 6 bitplanes (`336 × 256`, stride `0x2a`). |
| `0x00c4ebdc` | Plot 64 background stars onto Bitplane 2 (`y = 0x400/(r+16)-6`). |
| `0x00c4ec1a` | Blit hills (`y=190..237`, mask `0x2a`) and 3 hangars (`y=222..237`, mask `0x15`). |
| `0x00c4edc6` | Clear upper playfield rows `0..207` (`BLTSIZE=0x3415`), preserving hangars. |
| `0x00c4eed8` | Title/credits text draw sequence. |
| `0x00c4eff0` | Setup/menu loop rendering and setup input polling. |
| `0x00c4f216` / `0x00c4f234` | Slot assignment cycling/render update. |
| `0x00c4f2b8` | Gameplay loop setup (`CLXCON = 0x0410`, per-plane `+0x18`/`+0x1a` collision masks). |
| `0x00c4f43a` | Frame-end `CLXDAT` read ANDed with plane `-$2(a0)` gates into `0x00c504fc`. |
| `0x00c4f4ea` | Game-over/winner messaging path. |
| `0x00c4f628` / `0x00c4f66a` | Sprite header commit and horizontal wrap in `[0x3700, 0xDF00)`. |
| `0x00c4f710` / `0x00c4f772` | 8-slot projectile update loop and 2×2 XOR dot plot on Bitplane 5. |
| `0x00c4f7bc` | Cloud drift update (`-1 px` every `0x40` frames, `y=80..135`, mask `0x05`). |
| `0x00c4f7f2` / `0x00c4f82c` | BCD life counter HUD blitter on Bitplane 2 (row `240`). |
| `0x00c4f862` | Pause wait loop. |
| `0x00c4f8d0` | Plane init/respawn setup. |
| `0x00c4f994` | Pre-launch gate. |
| `0x00c4f9e2` | Runway acceleration / active flight entry path. |
| `0x00c4fa28` | Active flight update. |
| `0x00c4fac4` | Stall/dive recovery update. |
| `0x00c4fb44` | Crash/explosion and respawn cycle. |
| `0x00c4fbf2` | Angle update from turn input. |
| `0x00c4fc22` | Velocity vector from speed and heading. |
| `0x00c4fc4e` | Position integration. |
| `0x00c4fc74` | Collision/ground gate. |
| `0x00c4fc94` / `0x00c4fd54` | Shot spawn / projectile seed and `y >= 0x6f80` slot cleanup. |
| `0x00c4fd5c` | `OUT TO LUNCH` control handler. |
| `0x00c4fd6a` | First joystick handler. |
| `0x00c4fd84` | Second joystick handler. |
| `0x00c4fdc2` | `KEYS <SHIFT=Z=X>` handler. |
| `0x00c4fde6` | Cursor keys handler. |
| `0x00c4fe0a` | Third joystick handler. |
| `0x00c4fe22` | Fourth joystick handler. |
| `0x00c4ff2a` | Descriptor commit to hardware registers. |

## Recovered Runtime Strings

- `VER: Dogfight_Simulator 1.2b (12-12-94)`
- `FIRST JOYSTICK`
- `SECOND JOYSTICK`
- `KEYS <SHIFT=Z=X>`
- `CURSOR KEYS`
- `THIRD JOYSTICK`
- `FOURTH JOYSTICK`
- `OUT TO LUNCH`
- `PRESS F5 TO START`
- `OR ESC TO QUIT`
- `;; PAUSED ;;`
- `GAME OVER`
- `PLAYER x`
- `IS THE WINNER`
- `IT[S A DRAW`

## Setup Input Mapping

The setup loop around `0x00c4f0f0` checks debounced key flags:

| Key flag | Meaning |
| --- | --- |
| `0xc5064e` | Cycle slot 1 assignment. |
| `0xc5064f` | Cycle slot 2 assignment. |
| `0xc50650` | Cycle slot 3 assignment. |
| `0xc50651` | Cycle slot 4 assignment. |
| `0xc50652` | Start match, F5 path. |
| `0xc50643` | Setup exit path, Esc path. |

Assignment table at `0xc50262` pairs each visible label with a handler pointer.

## Gameplay Pause/Quit Path

The main gameplay loop around `0x00c4f2b8` checks:

| Key flag | Meaning |
| --- | --- |
| `0xc50617` | Pause trigger, calls pause flow at `0x00c4f862`. |
| `0xc5060e` | Quit/exit condition path. |

This matches the original manual behavior: `P` pauses and `Q` quits.

## Plane State Fields Identified

Offsets are relative to the per-plane state pointer in `a0`.

| Offset | Meaning |
| --- | --- |
| `+0x04` | Current plane update function pointer. |
| `+0x08` | Associated render/object pointer. |
| `+0x18` | Collision/mask word used by collision gate. |
| `+0x1a` | Player/color/collision-related word, used during explosion setup. |
| `+0x1c` | World X coordinate. |
| `+0x1e` | World Y coordinate. |
| `+0x20` | Scalar speed. |
| `+0x22` | X velocity. |
| `+0x24` | Y velocity. |
| `+0x26` | Hardware color/register offset used during crash color writes. |
| `+0x28` | Lives/active flag checked during respawn cycle. |
| `+0x29` | Heading byte. |
| `+0x2a` | Turn input byte. |
| `+0x2b` | Fire/control latch. |
| `+0x2c` | Cooldown/counter byte, used by shots and explosion timing. |

## Extracted Flight Constants

| Constant | Original evidence | Meaning |
| --- | --- | --- |
| `0x0005` | `addi.w #$5, $20(a0)` at `0x00c4f9ea` | Runway acceleration per tick. |
| `0x0300` | clamps at `0x00c4f9f0` and `0x00c4fa40` | Speed cap. |
| `0x0180` | threshold/clamp around `0x00c4fa74` and `0x00c4fa80` | Takeoff/stall/recovery speed threshold. |
| `0x1600` | compare at `0x00c4fa6a` and `0x00c4fb04` | Low-altitude/stall recovery gate. |
| `0x8600` | compare at `0x00c4fc82` | Ground/world lower limit collision gate. |
| `0x3700` | projectile seed subtract at `0x00c4fd02` | World X base offset. |
| `0x1200` | projectile seed subtract at `0x00c4fd16` | World Y base offset. |
| `0x6f80` | projectile vertical compare at `0x00c4fd20` | Projectile/world vertical limit. |
| `0x20` | shot cooldown set at `0x00c4fcc2` | Shot cooldown ticks. |
| `0x0400` | shot speed seed at `0x00c4fcc8` | Projectile speed scalar before heading vector multiply. |
| `0x3700` / `0xDF00` | wrap at `0x00c4f682` / `0x00c4f69a` | World X range (span `0xA800 = 336 * 128`). |
| `0xA780` | compare at `0x00c4f740` | Projectile horizontal edge cleanup (no wrap). |
| `0x00C0` | unshifted `muls` at `0x00c4fcea` / `0x00c4fcf0` | Projectile nose offset scale (`12 px` when `|dx|=8`). |
| `0x0410` | `move.w #$410, $98(a0)` at `0x00c4f3ca` | `CLXCON`: Playfield 1 (Bitplane 5) + even sprites 0/2/4/6. |
| `0x00c5030a` | 32-word copper/Amiga palette table | Colors 0–31 (12-bit `$0RGB`, includes cloud whites, plane colors, explosion flash). |
| `0x00c502c2` | lookup in `0x00c4fc22` and `0x00c4fc94` | Heading vector table. |
| `0x00c502f2` | lookup in active flight update | Turn/heading speed delta table. |

## Heading And Velocity Model

Heading vector table at `0x00c502c2`:

```text
(-8, 0), (-7, -4), (-4, -7), (0, -8),
(4, -7), (7, -4), (8, 0), (7, 4),
(4, 7), (0, 8), (-4, 7), (-7, 4)
```

Velocity update at `0x00c4fc22`:

```text
headingIndex = headingByte >> 4
(dx, dy) = headingTable[headingIndex]
vx = (speed * dx) >> 4
vy = (speed * dy) >> 4
```

Turn input is byte-sized and normalized by handlers to:

```text
0xfc = -4
0x00 = 0
0x04 = +4
```

The heading byte is updated by `angle += turn_input` at `0x00c4fbf2`, with wrap correction near nibbles `0x0f` and `0x0c`.

## Flight Update Behavior

The flight loop is a state machine, not continuous aerodynamics.

1. Runway mode waits for fire/control latch.
2. While no turn is held, fire adds `0x0005` speed per tick and integrates forward.
3. Once turn input is present, the update function switches to active flight immediately.
4. Active flight updates heading, applies the speed delta table, spawns shots when fire is held, clamps speed, integrates position, and checks collision/ground.
5. Low-altitude or low-speed conditions switch to recovery; this is an OR branch in the 68k code, not an AND condition.
6. Recovery applies a gravity-like increment to vertical velocity and exits only when heading bucket `9` and vertical speed are sufficient.

Adapter warning: the heading byte is not a simple linear Swift angle. Rendering should use the recovered heading vector bucket. For example, heading `0x60` indexes vector `(8, 0)` and must render facing right.

Speed delta table at `0x00c502f2`:

```text
0, 0, -1, -3, -1, 0, 0, 0, 1, 3, 1, 0
```

This explains why the original flight feel is discrete and arcade-like rather than lift/drag-based.

## Shot Spawn Behavior

Shot spawn around `0x00c4fc94`:

- If cooldown byte `+0x2c` is nonzero, it decrements and returns.
- If fire latch `+0x2b` is clear, it returns.
- If a projectile slot is free, cooldown is set to `0x20`.
- Projectile velocity uses heading table with speed scalar `0x0400`.
- Projectile position starts from plane position minus world base offsets plus a nose offset based on heading vector and scalar `0x00c0`.
- Vertical projectile limit compares against `0x6f80`.

This is the next best extraction target for improving bullet speed, muzzle position, and fire cadence in the Swift prototype.

## Current Swift Mapping

The recovered flight model is implemented in `PhysicsPrototype/Sources/DogfightPhysics/FlightModelOriginal.swift`. Combat integration in `PhysicsPrototype/Sources/DogfightPhysics/CombatModel.swift` now uses the original projectile spawn output for original-flight planes and keeps original exploding planes in the recovered countdown/respawn state machine.

Known gaps to extract next:

1. Life decrement ownership around `+0x28` for all non-projectile crash cases.
2. Exact setup handler-to-device mapping for modern keyboard/controller inputs.
3. Explosion animation/color writes (`0x00c4fb84`–`0x00c4fb9a` writes `$000`/`$fe0`/`$f10` into sprite color regs).
4. Live FS-UAE side-by-side timing verification once `fs-uae` is reinstalled locally.
