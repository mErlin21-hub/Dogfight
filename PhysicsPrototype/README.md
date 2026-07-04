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
- local match loop with player seats, kill limit, and time limit
- `FlightModelOriginal`: recovered fixed-point runtime flight model constants/step order for 1:1 A/B validation

## Run

```sh
swift run DogfightPhysicsChecks
swift run DogfightPhysicsPrototype
swift run DogfightMacShell
```

## Controls

- Setup: `F1`..`F4` cycle player control sources, `F5` starts, `Esc` quits
- Match: player inputs follow setup assignments; `P` pauses, `Q` quits
