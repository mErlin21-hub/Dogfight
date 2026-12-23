# Dogfight Physics Prototype

This Swift package holds the first playable physics slice for the Dogfight Arena remake.

## What it models

- gravity
- thrust in the plane's facing direction
- floaty rotation
- drag and lift
- stall trigger on slow climbing flight
- stall recovery when the nose points down and speed returns
- screen wraparound
- bullets, kills, and respawns
- local match loop with player seats, 10-life elimination, kill limit, and time limit
- original-style runway phase where fire accelerates before takeoff
- setup/start parity controls in the Mac shell
- retained AppKit shell lifecycle when run through SwiftPM

## Run

```sh
swift run DogfightPhysicsChecks
swift run DogfightPhysicsPrototype
swift run DogfightMacShell
```

## Build the macOS app

From the repository root:

```sh
tools/build_macos_app.sh
open "$HOME/Applications/Dogfight Arena 0.2.11.app"
```

The builder creates a release-mode, ad-hoc signed app in `~/Applications` and a portable ZIP in the repository's `dist/` directory, both named with the current repository version. It refuses to replace either artifact. Set `DOGFIGHT_APP_DIR` to choose another non-iCloud app location. The ZIP remains stable inside an iCloud-backed workspace, where Finder metadata can invalidate a bare signed app.

The Mac shell deliberately uses a small, banded Amiga-inspired palette, detailed clean-room replacement aircraft, sparse game chrome, and generated mono 8-bit effects. Public v1.2B screenshots and recovered sample metadata are measurement references only; no original pixels or sample bytes ship in the package.
Successful stall recovery plays a short clean-room engine-catch cue as the plane returns to normal flight.

## Controls

- Press Space or Return on the credited title screen to open pilot assignment.
- Connect macOS-compatible game controllers before assigning seats.
- `F1`-`F4` cycle each seat through the four keyboard layouts, connected controllers, and `OUT TO LUNCH`.
- `F5` starts the match.
- `P` pauses, `Esc` restarts, and `Cmd+Q` quits.
- Keyboard 1: `A` / `D` rotate, `W` or `Space` action.
- Keyboard 2: left / right arrows rotate, up arrow or Return action.
- Keyboard 3: `J` / `L` rotate, `I` or `U` action.
- Keyboard 4: `F` / `H` rotate, `T` or `Y` action.
- Extended controller: left stick or d-pad rotates; A or B/right shoulder performs the parity action.
- Micro controller: d-pad rotates; A or X performs the parity action.

The parity flight model uses the original one-button behavior: action starts runway acceleration and fires once airborne.
Original-flight shots follow the recovered non-wrapping `336 × 256` Bitplane-5 bounds (`0xA780 × 0x6F80`) with unshifted `0x00C0` nose clearance; legacy bullets wrap horizontally with a finite travel range. The three Bitplane-5 hangars are solid obstacles, while hills, stars, and leftward mid-sky clouds do not collide. Entering or leaving fullscreen clears held input and simulation backlog. Turning off the runway normalizes departure speed to prevent delayed launch from creating a persistent speed advantage.
Airborne planes destroy each other on contact without awarding either player a score. Planes on the runway do not collide.
