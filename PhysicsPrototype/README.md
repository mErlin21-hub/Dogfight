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

## Controls

- `F1`-`F4` cycle original-style player control assignments before start, including `OUT TO LUNCH`.
- `F5` starts the match.
- `P` pauses and `Q` quits.
- P1: `A` / `D` rotate, `W` thrust, `Space` fire / runway acceleration.
- P2: left / right arrows rotate, up arrow thrust, Return fire / runway acceleration.
- P3: `J` / `L` rotate, `I` thrust, `U` fire / runway acceleration.
- P4: `F` / `H` rotate, `T` thrust, `Y` fire / runway acceleration.
