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

## Run

```sh
swift run DogfightPhysicsChecks
swift run DogfightPhysicsPrototype
swift run DogfightMacShell
```

## Controls

- `A` / `D` or left / right arrows to turn
- `W` or up arrow to thrust
- `Space` to fire
