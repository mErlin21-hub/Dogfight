# Runtime Function Translation Spec

This file is the working bridge from recovered 68k runtime disassembly to the Swift remake. Each section records the original address, observed state offsets, pseudo-code, and Swift translation status.

## Plane Dispatcher

### `0x00c4f8c4` - call plane handlers

```text
a5 = *(a0 + 0x00); jsr(a5)
a5 = *(a0 + 0x04); jmp(a5)
```

The per-plane state has at least two function pointers. The second one at `+0x04` is the main update-state handler used by runway, flight, recovery, crash, and respawn.

Swift status: represented by `FlightOriginalMode`, not literal function pointers.

## Lives And Respawn Setup

### `0x00c4f8b0` - decrement life and refresh object state

```text
d0 = byte(a0 + 0x28)
d1 = 1
sbcd d1, d0
byte(a0 + 0x28) = d0
call 0x00c4f7f2
return
```

`+0x28` behaves like the remaining-life/active byte for post-crash handling. The code decrements it during the crash-to-respawn path, before checking whether the player is out.

Swift status: `CombatPlaneState.livesRemaining` mirrors this field. Original-flight crash handling should decrement only after the explosion countdown, not at projectile impact time.

### `0x00c4f8d0` - plane init / runway respawn

```text
word(a0 + 0x1e) = 0x8600   ; runway Y
byte(a0 + 0x2c) = 0        ; cooldown/counter
long(a0 + 0x04) = 0x00c4f994 ; pre-launch gate
restore render/copper colors from table

if a0 == 0x00c50530:
    word(a0 + 0x1c) = 0x7e80
    byte(a0 + 0x29) = 0x08
    long(a0 + 0x0c) = 0x3f14
elif a0 == 0x00c50560:
    word(a0 + 0x1c) = 0x9700
    byte(a0 + 0x29) = 0x68
    long(a0 + 0x0c) = 0x4214
elif a0 == 0x00c50590:
    word(a0 + 0x1c) = 0xd280
    byte(a0 + 0x29) = 0x08
    long(a0 + 0x0c) = 0x3f14
else:
    word(a0 + 0x1c) = 0x4300
    byte(a0 + 0x29) = 0x68
    long(a0 + 0x0c) = 0x4214
return
```

Swift status: represented by `FlightModelOriginal.runwayState(playerID:livesRemaining:)`, used both on shell start and original crash respawn. The returned mode is `.prelaunch`, matching the function pointer installed here. Also sets per-plane hardware collision words via `FlightModelOriginal.collisionWord(playerID:)`.

## Runway And Flight

### `0x00c4f994` - pre-launch gate

```text
if byte(a0 + 0x2b) == 0:
    return
long(a0 + 0x04) = 0x00c4f9e2
word(a0 + 0x20) = 0
set render/object launch fields
return
```

The first press of fire/control on the runway arms the runway acceleration handler and resets speed to zero.

Swift status: approximated by starting directly in `.runway`; the speed reset is implicit for runway starts.
Swift status: implemented as `FlightOriginalMode.prelaunch`. The first fire/control frame arms `.runway` and resets speed, but does not accelerate until the next `0x00c4f9e2` tick.

### `0x00c4f9e2` - runway acceleration / active-flight branch

```text
if byte(a0 + 0x2a) != 0:
    long(a0 + 0x04) = 0x00c4fa28
    word(a0 - 0x02) = 0xffff
    goto active_flight_update

word(a0 + 0x20) += 0x0005
if word(a0 + 0x20) >= 0x0300:
    word(a0 + 0x20) = 0x0300
call integrate_position_0x00c4fc4e
if collision_gate(mask=0x001e):
    long(a0 + 0x04) = 0x00c4fb44
return
```

Important: there is no `speed >= 0x0180` gate before switching to active flight. Turning early switches into active flight, where low speed routes into recovery.

Swift status: implemented in `FlightModelOriginal.updateRunway`.

### `0x00c4fa28` - active flight update

```text
call update_heading_0x00c4fbf2
headingIndex = d0 >> 4
speed += speedDeltaTable[headingIndex]
call shot_spawn_0x00c4fc94
if speed >= 0x0300: speed = 0x0300
call integrate_position_0x00c4fc4e
if collision_gate(mask=0x7e1e):
    handler = crash_0x00c4fb44
    return
if y < 0x1600:
    speed = 0x0180
    call velocity_from_speed_heading_0x00c4fc22
    vy = 0
    goto recovery
if speed < 0x0180:
    goto recovery
return

recovery:
    handler = 0x00c4fac4
    start recovery render/object animation
    return
```

Important: low altitude OR low speed enters recovery. It is not an AND condition.

Swift status: implemented in `FlightModelOriginal.updateFlight`.

### `0x00c4fac4` - recovery update

```text
call update_heading_0x00c4fbf2
call shot_spawn_0x00c4fc94
x += vx
vy += 1
y += vy
if collision_gate(mask=0x7e1e):
    handler = crash_0x00c4fb44
    return
if y < 0x1600 and vy < 0:
    vy = 0
if (heading >> 4) == 9 and (vy * 2) >= 0x0180:
    speed = vy * 2
    handler = 0x00c4fa28
return
```

Swift status: implemented. Physics X integration does not wrap inside `step(...)`; sprite horizontal wrapping into `[0x3700, 0xDF00)` occurs at frame commit (`0x00c4f66a`).

## Crash And Explosion

### `0x00c4fb44` - crash/explosion entry

```text
start crash sound/animation
long(a0 + 0x0c) = 0x4514
byte(a0 + 0x2c) = 4
byte(a0 + 0x29) = 0x7f
write crash colors
word(a0 - 0x02) = ~word(a0 + 0x1a)
long(a0 + 0x04) = 0x00c4fbb4
return
```

Swift status: represented by mode `.exploding`, heading `0x7f`, and counter `4`.

### `0x00c4fbb4` - explosion countdown and respawn

```text
byte(a0 + 0x29) -= 8
if heading is still positive:
    return
byte(a0 + 0x29) = 0x7f
byte(a0 + 0x2c) -= 1
if counter is still positive:
    return
long(a0 + 0x04) = 0x00c4f8d0
call decrement_life_0x00c4f8b0
if byte(a0 + 0x28) != 0:
    return
long(a0 + 0x04) = 0x00c4fbea
return
```

Swift status: original-flight crash should keep stepping `.exploding`; when it returns to runway it should reset through the same spawn table as `0x00c4f8d0` and decrement one life.

## Heading And Integration

### `0x00c4fbf2` - update heading

```text
d0 = byte(a0 + 0x29)
d0 += byte(a0 + 0x2a)
d1 = d0 >> 4
if d1 == 0x0f:
    d0 -= 0x40
elif d1 == 0x0c:
    d0 += 0x40
byte(a0 + 0x29) = d0
return d0
```

Swift status: implemented in `FlightModelOriginal.updateHeading`.

### `0x00c4fc22` - velocity from speed and heading

```text
speed = word(a0 + 0x20)
headingIndex = byte(a0 + 0x29) >> 4
(dx, dy) = headingTable[headingIndex]
vx = (speed * dx) >> 4
vy = (speed * dy) >> 4
word(a0 + 0x22) = vx
word(a0 + 0x24) = vy
```

Heading table at `0x00c502c2`:

```text
(-8, 0), (-7, -4), (-4, -7), (0, -8),
(4, -7), (7, -4), (8, 0), (7, 4),
(4, 7), (0, 8), (-4, 7), (-7, 4)
```

Swift status: implemented. Renderer angle must come from this vector table; the heading byte is not a linear angle.

### `0x00c4fc4e` - integrate position

```text
call velocity_from_speed_heading_0x00c4fc22
x += vx
y += vy
update render/object speed field
return
```

Swift status: should update X/Y without wrapping.

## Collision And Shot Spawn

### `0x00c4f3c4` / `0x00c4f43a` - main gameplay loop and `0x00c504fc` collision mask

```text
CLXCON ($dff098) = 0x0410        ; ENBP5=1, MVBP5=1, even sprites 0,2,4,6 enabled
read CLXDAT ($dff00e)            ; clear stale latch
word(0x00c504fc) = 0

each 50 Hz frame:
    commit sprite headers & wrap X in [0x3700, 0xdf00)  (0x00c4f628)
    draw BCD life counters on Bitplane 2                (0x00c4f7f2)
    run plane dispatchers for slots 0..3                (0x00c4f8c4)
    update audio/copper descriptors                     (0x00c4fe4c, 0x00c4ff2a)
    re-commit sprite headers                            (0x00c4f628)
    update all 8 projectile slots                       (0x00c4f710)
    every 0x40 (64) frames, shift cloud X left by 1 px  (0x00c4f7bc)
    d0 = CLXDAT ($dff00e)
    d0 &= word(0x00c504fe)       ; plane 0 gate (plane struct - 0x02)
    d0 &= word(0x00c5052e)       ; plane 1 gate
    d0 &= word(0x00c5055e)       ; plane 2 gate
    d0 &= word(0x00c5058e)       ; plane 3 gate
    word(0x00c504fc) = d0
```

Per-plane collision words initialized at `0x00c4f34e`–`0x00c4f3a8`:

| Player | Struct | `+0x18` (all hits) | `+0x1a` (sprite-vs-sprite) | Playfield 1 bit |
| --- | --- | --- | --- | --- |
| P0 | `0x00c50500` | `0x0e22` | `0x0e00` | `0x0002` |
| P1 | `0x00c50530` | `0x3244` | `0x3200` | `0x0004` |
| P2 | `0x00c50560` | `0x5488` | `0x5400` | `0x0008` |
| P3 | `0x00c50590` | `0x6910` | `0x6800` | `0x0010` |

Each plane writes `-$2(a0) = ~$1a(a0)` on init/runway/crash/inactive (disabling sprite-vs-sprite collision bits for that plane while keeping Playfield 1 active) and writes `0xffff` upon entering active flight (`0x00c4fa22`). Runway calls `0x00c4fc74` with `d0 = 0x001e` (Bitplane 5 vs sprites only); flight and recovery pass `d0 = 0x7e1e` (Bitplane 5 vs sprites + airborne sprite-vs-sprite).

### Bitplane layout (`0x00c4e964`, `0x00c4ebdc`–`0x00c4eca2`, `0x00c4edc6`)

Allocates 6 bitplanes of `336 × 256` (`0x150 × 0x100`, row stride `0x2a = 42` bytes) at `0x00c503d0`–`0x00c503e4`.

- **Bitplane 5 (`0x00c503e0`, ONLY colliding playfield):**
  - Active 2×2 XOR projectiles drawn by `0x00c4f772`.
  - Three solid hangars drawn by `0x00c4ec3c`–`0x00c4ec9e` (plane mask `d2 = 0x15`, bitplanes 1/3/5) at `y = 222..237` (`0xde..0xed`):
    - Left: `x = 0..15` (`0x000`, width `16`, height `16`)
    - Center: `x = 152..183` (`0x098`, width `32`, height `16`)
    - Right: `x = 320..335` (`0x140`, width `16`, height `16`)
  - Gameplay screen clear `0x00c4edc6` uses `BLTSIZE = 0x3415` (`208` rows × `21` words = rows `0..207`), leaving the hangars intact as solid collision obstacles during play.
- **Non-colliding layers:**
  - 64 stars (`0x00c4ebdc`, Bitplane 2, `y = 0x400 / (r + 16) - 6`).
  - Hills (`0x00c4ec1a`, `y = 190..237`, `x = 0..335`, mask `d2 = 0x2a` = bitplanes 2/4/6).
  - Moving cloud (`0x00c4f7bc`, `y = 80..135`, mask `d2 = 0x05` = bitplanes 1/3; occludes without colliding).
  - HUD BCD life counters (`0x00c4f7f2`, `y = 240..255`, Bitplane 2, X = `16, 112, 192, 288`).
- **Ground crash:** strictly `plane.y > 0x8600` (`0x00c4fc82`).

### `0x00c4f66a` - sprite header commit and horizontal wrap

```text
if handler == 0x00c4fbea:
    clear sprite header; return
if word(a0 + 0x1c) < 0x3700:
    word(a0 + 0x1c) += 0xa800    ; 336 * 128
elif word(a0 + 0x1c) >= 0xdf00:
    word(a0 + 0x1c) -= 0xa800
```

Runway spawn centers `(24, 143, 192, 311)` px (16×16 sprites) sit cleanly between the 3 hangars (`0..15`, `152..183`, `320..335`).

### `0x00c4fc74` - collision/ground gate

```text
d0 &= word(0x00c504fc)
d0 &= word(a0 + 0x18)
if d0 != 0:
    return 0xff
if word(a0 + 0x1e) > 0x8600:
    return 0xff
return 0
```

Swift status: global collision mask source `0x00c504fc` and Bitplane 5 hangar geometry are now fully recovered. `FlightModelOriginal.overlapsHangar(_:)` and `CombatModel.stepOriginalFlight` feed the per-player Playfield 1 collision bit into `environmentCollisionMask` matching the 1-frame hardware `CLXDAT` timing.

### `0x00c4fc94` / `0x00c4fd54` - shot spawn and cleanup

```text
if byte(a0 + 0x2c) != 0:
    byte(a0 + 0x2c) -= 1
    return
if byte(a0 + 0x2b) == 0:
    return
find one of two projectile slots from long pointers at a0 + 0x10
if both slots active:
    return
byte(a0 + 0x2c) = 0x20
projectileSpeed = 0x0400
noseOffset = 0x00c0
headingIndex = byte(a0 + 0x29) >> 4
(dx, dy) = headingTable[headingIndex]
proj.vx = (projectileSpeed * dx) >> 4
proj.vy = (projectileSpeed * dy) >> 4
noseX = noseOffset * dx         ; NOTE: NOT shifted right by 4 (12 px at |dx|=8)
noseY = noseOffset * dy         ; NOTE: NOT shifted right by 4
proj.x = (plane.x - 0x3700) + noseX
if proj.x == 0:
    return
proj.y = (plane.y - 0x1200) + noseY
if uint16(proj.y) >= 0x6f80:
    word(proj + 0x00) = 0       ; 0x00c4fd54 cleanup
else:
    plot 2x2 XOR dot at (proj.x >> 7, proj.y >> 7) on Bitplane 5 (0x00c4f772)
    start shot sound/animation
return
```

### `0x00c4f710` / `0x00c4f772` - projectile update loop and Bitplane 5 XOR plot

```text
8 slots at 0x00c505be (2 per plane, 8 bytes each: x, y, vx, vy; x == 0 = inactive)
for each slot:
    if x == 0: continue
    xor_plot_2x2(x >> 7, y >> 7)     ; erase old dot on Bitplane 5 (0x00c503e0)
    x += vx
    y += vy
    if uint16(x) >= 0xa780 || uint16(y) >= 0x6f80 || x == 0:
        slot.x = 0                   ; deactivate (no horizontal wrap, no range cap)
        continue
    xor_plot_2x2(x >> 7, y >> 7)     ; draw new dot on Bitplane 5
```

Swift status: implemented in `FlightModelOriginal.spawnProjectileIfNeeded(_:)`, `FlightModelOriginal.stepProjectile(_:)`, and `CombatModel`'s bullet update loop (using `CombatBullet.originalProjectile`).

### `0x00c4f7bc` - moving cloud

Cloud X is initialized randomly in `0..335` (`0x150`). Every `0x40` (64) frames (`1.28 s`), cloud X decrements by 1 px, wrapping `0 -> 335`, blitted at `y = 0x50` (80), height `0x38` (56 px, `y = 80..135`), width 8 words (128 px). Mask `d2 = 0x05` (Bitplanes 1 and 3 only — occludes without colliding).

### `0x00c4f7f2` / `0x00c4f82c` - HUD BCD life counters

Lives are stored in BCD (`0x10` = 10, decremented via `sbcd`). Drawn on Bitplane 2 (`0x00c503d4`) at row `240` (`0x2762 / 42`), 16 px tall, at byte offsets `0x2762` (X=`16`), `0x276e` (X=`112`), `0x2778` (X=`192`), `0x2784` (X=`288`).

## Setup Assignment Cycling

### `0x00c4f216` / `0x00c4f234` - cycle and render setup slot assignment

```text
slotOffset = slotIndex << 2
assignmentPointer[slot] += 8
render_current_assignment:
    entry = assignmentPointer[slot]
    labelPtr = long(entry)
    handlerPtr = long(entry + 4)
    if handlerPtr == 0:
        assignmentPointer[slot] = 0x00c50262
        retry
    planeState[slot].inputHandler = handlerPtr
    render label and plane icon
```

Swift status: label cycling is implemented in the Mac shell. Device handler semantics are still mapped to modern keyboard controls rather than original joystick/CIAA reads.

## Input Handlers

### `0x00c4fd5c` / `0x00c4fd6a` / `0x00c4fd84` / `0x00c4fdc2` / `0x00c4fde6` - input latch and turn byte

```text
inactive handler:
    byte(a0 + 0x2b) = 0
    byte(a0 + 0x2a) = 0

joystick handlers:
    byte(a0 + 0x2b) = fire_button_pressed ? 0xff : 0
    d0 = joystick_direction_bits

keyboard handlers:
    byte(a0 + 0x2b) = fire_key_state
    if left_key:  byte(a0 + 0x2a) = 0xfc ; signed -4
    if right_key: byte(a0 + 0x2a) = 0x04
    else:         byte(a0 + 0x2a) = 0
```

Swift status: implemented through `FlightOriginalInput` as `thrustPressed`/fire latch and normalized turn output `-4`, `0`, `+4`. The local shell maps modern keys onto these recovered byte values.
