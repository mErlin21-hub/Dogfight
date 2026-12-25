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
open "/Applications/Dogfight Arena.app"
```

The builder creates a single release-mode, ad-hoc signed `/Applications/Dogfight Arena.app` (with a clean-room icon) and a portable versioned ZIP in the repository's `dist/` directory. It replaces the previous `/Applications/Dogfight Arena.app` in place so only one clean app stays installed. Set `DOGFIGHT_APP_DIR` to choose another non-iCloud app location. The ZIP remains stable inside an iCloud-backed workspace, where Finder metadata can invalidate a bare signed app.

The Mac shell deliberately uses a small, banded Amiga-inspired palette, crisp resolution-independent vector WWI biplanes, sparse game chrome, and generated mono 8-bit effects. Public v1.2B screenshots and recovered sample metadata are measurement references only; no original pixels or sample bytes ship in the package.
Successful stall recovery plays a short clean-room engine-catch cue as the plane returns to normal flight.

## Controls

- Press Space or Return (or controller A) on the credited title screen to open pilot assignment.
- Connect macOS-compatible game controllers anytime — live hot-plug is supported; press `A` on an unassigned controller to join the next open seat.
- `1`-`4` (or click a seat row, or `F1`-`F4`) cycle each seat through the four 3-key keyboard layouts, connected controllers, `AI BOT · EASY`, `AI BOT · NORMAL`, `AI BOT · ACE`, and `OUT TO LUNCH`.
- `M` cycles Mode (`10 LIVES`, `10 KILLS`, `3 MIN TIME`), `B` cycles Map (`CLASSIC AIRFIELD`, `TWIN PEAKS CANYON`, `OPEN SEA CARRIER`), `G` toggles Balloons & Zeppelins (`+1 LIFE / 5 PTS`, collidable, works in FFA & 2v2 Teams), `N` cycles Rules (`STANDARD`, `SUDDEN DEATH`, `DYNAMIC WIND`), `T` toggles Teams (`FREE FOR ALL` / `2V2`), `V` cycles Sky Theme.
- Settings (mode, map, rules, teams, sky theme, mute, and keyboard/bot seat layout) persist automatically between launches.
- `Space`/`Return` (or click `START MATCH`, or `F5`) starts the match.
- `P` pauses, `Esc` returns to setup/restarts, and `Cmd+Q` quits.
- Keyboard 1: `A` / `D` rotate, `W` launch/fire.
- Keyboard 2: `←` / `→` rotate, `↑` launch/fire.
- Keyboard 3: `J` / `L` rotate, `I` launch/fire.
- Keyboard 4: `F` / `H` rotate, `T` launch/fire.
- Extended controller: left stick or d-pad rotates; `A`, `B`, `X`, `R1`, or `R2` launches/fires; `Menu` starts/pauses.
- Micro controller: d-pad rotates; `A` or `X` launches/fires; `Menu` starts/pauses.

The parity flight model uses the original one-button behavior: action starts runway acceleration and fires once airborne.
Original-flight shots follow the recovered non-wrapping `336 × 256` Bitplane-5 bounds (`0xA780 × 0x6F80`) with unshifted `0x00C0` nose clearance; legacy bullets wrap horizontally with a finite travel range. The three Bitplane-5 hangars are solid obstacles, while hills, stars, and leftward mid-sky clouds do not collide. Entering or leaving fullscreen clears held input and simulation backlog. Turning off the runway normalizes departure speed to prevent delayed launch from creating a persistent speed advantage.
Airborne planes destroy each other on contact without awarding either player a score. Planes on the runway do not collide.
