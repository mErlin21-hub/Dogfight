# Dogfight Arena Sprint Plan (Revised with Emulator Learning)

This plan incorporates all collected findings, including live vAmiga runtime validation.

## Status

| Sprint | Status |
|--------|--------|
| Sprint 1: Flight Parity Lock | ✅ Complete — 5/5 tests passing (2026-07-06) — Q-quit removed (conflicts WASD) |
| Sprint 2: Match Flow Parity | ✅ Complete — 9/9 tests passing (2026-07-06) — moving clouds with occlusion added |
| Sprint 3: Scale and Validation | ✅ Complete — 4-player playtest signed off (2026-12-25); added live controller press-to-join, 3-key keyboard layouts, Mac-friendly `1`-`4`/`Space` lobby controls, forgiving hangar hitboxes, prettier hangars, Dynamic Wind, and cleaned menu copy |
| Sprint 4: Gameplay & Polish Pass | ✅ Complete (v0.5.3) — smooth high-altitude randomized AI Bot pilots (turn-lock, shallow climbs, zoom maneuvers, recovery shots), 2v2 Team Mode, crisp vector biplanes, persistent preferences, app icon & `/Applications` install |
| Sprint 5: Modes, Maps & 120 Hz | ✅ Complete (v0.6.1) — bot difficulty tiers (`EASY`/`NORMAL`/`ACE`), 120 Hz ProMotion frame interpolation, collidable Balloons & Zeppelins option (`G`: `+1 LIFE / 5 PTS` in FFA & 2v2), and 3 symmetric Arena Maps (`Airfield`, `Canyon`, `Carrier`) |
| Sprint 6: Google TV / Android TV Edition | ✅ Complete (v0.7.0 + DualSense/ANR fix in v0.8.0) — native Java `SurfaceView` + `SoundPool` port with full parity, Leanback banner/icon, DualSense `Generic.kl` remapping, lock-free input queue, cached gamepad detection, and GPU `lockHardwareCanvas()` rendering on Philips Google TV `<tv-ip>` |
| Sprint 7: HTML5 Web Edition (GitHub Pages & itch.io) | ✅ Complete (v0.9.2) — zero-dependency ES module port with Canvas 2D vector renderer, Web Audio mixer, 4-player keyboard/gamepad support, public GitHub Pages landing page + embedded [YouTube trailer](https://youtu.be/YRV9LZmajlQ) + 4 `1280×720` screenshots, native `DogfightTrailerRenderer` (1080p60 MP4 + animated itch.io cover GIF), automated GitHub Pages + itch.io `butler` CI deploy |

## Why emulator runtime matters

Running the original in an emulator lets us measure behavior that static unpacking cannot reliably reveal:
- timing feel (acceleration and turn response over time)
- runway takeoff threshold in real play
- stall onset and recovery windows under player input
- kill and respawn rhythm during chaotic 2-4 player rounds
- UI flow and friction in seat assignment/start loop

## Sprint 1: Flight Parity Lock (50 fps)

Goal: Reproduce the original flight loop feel before adding modern modes.

Tickets:
1. Implement deterministic fixed-step simulation at 50 Hz.
   - Acceptance criteria:
     - Core simulation advances in fixed dt = 0.02 seconds.
     - Rendering loop may run at other rates, but simulation state progression remains deterministic.
   - Target files:
     - PhysicsPrototype/Sources/DogfightPhysics/FlightModel.swift
     - PhysicsPrototype/Sources/DogfightPhysicsPrototype/main.swift
     - PhysicsPrototype/Sources/DogfightMacShell/main.swift

2. Add runway/takeoff validation hooks.
   - Acceptance criteria:
     - Logs expose when thrust begins, liftoff occurs, and stall triggers/recovery events occur.
     - Logs are concise and can be toggled for debug runs.
   - Target files:
     - PhysicsPrototype/Sources/DogfightPhysics/FlightModel.swift
     - PhysicsPrototype/Sources/DogfightPhysicsPrototype/main.swift

3. Tune stall and recovery behavior against emulator observations.
   - Acceptance criteria:
     - Slow steep climb can trigger stall.
     - Nose-down dive at sufficient speed restores control.
     - Regression tests cover trigger and recovery paths.
   - Target files:
     - PhysicsPrototype/Sources/DogfightPhysics/FlightModel.swift
     - PhysicsPrototype/Tests/DogfightPhysicsTests/FlightModelTests.swift

## Sprint 2: Match Flow Parity (Original-first)

Goal: Mirror original match setup and life-based elimination loop.

Tickets:
1. Seat assignment parity (F1-F4 equivalent + inactive seat mode).
   - Acceptance criteria:
     - Up to 4 seats.
     - Each seat can be active or inactive (Out to Lunch equivalent).
     - Match starts only with enough active+ready seats.
   - Target files:
     - PhysicsPrototype/Sources/DogfightPhysics/MatchModel.swift
     - PhysicsPrototype/Sources/DogfightMacShell/main.swift

2. Life-based round win condition (default parity mode).
   - Acceptance criteria:
     - Each active player starts with 10 lives.
     - Death decrements life and schedules respawn until lives reach 0.
     - Last player with lives remaining wins.
   - Target files:
     - PhysicsPrototype/Sources/DogfightPhysics/CombatModel.swift
     - PhysicsPrototype/Sources/DogfightPhysics/MatchModel.swift

3. Preserve optional modern modes behind config.
   - Acceptance criteria:
     - Kill limit and time limit still supported but not default parity mode.
   - Target files:
     - PhysicsPrototype/Sources/DogfightPhysics/MatchModel.swift
     - PhysicsPrototype/Sources/DogfightMacShell/main.swift

## Sprint 3: Scale and Validation

Goal: Stabilize for 2-player first, then 4-player local.

Tickets:
1. Two-player tune pass.
   - Acceptance criteria:
     - Gameplay remains readable and controllable under repeated stalls, respawns, and collisions.
     - Tuning notes captured after short playtest runs.
   - Target files:
     - PhysicsPrototype/Sources/DogfightMacShell/main.swift
     - dogfight-phase0-findings.md

2. Four-player stress pass.
   - Acceptance criteria:
     - Controller assignment works for up to 4 players.
     - Respawn safety and scoring remain stable under heavy fire.
   - Target files:
     - PhysicsPrototype/Sources/DogfightPhysics/CombatModel.swift
     - PhysicsPrototype/Sources/DogfightPhysics/MatchModel.swift
     - PhysicsPrototype/Sources/DogfightMacShell/main.swift

## Emulator Measurement Protocol (Actionable)

Run these checks while vAmiga is open and log rough values.

1. Takeoff threshold trial.
   - Method:
     - Start from runway, hold thrust, avoid rotation until near runway end.
     - Repeat 5 times.
   - Record:
     - approximate seconds from thrust start to reliable liftoff input window.

2. Stall trigger trial.
   - Method:
     - Perform early aggressive climb at low speed.
     - Repeat 5 times.
   - Record:
     - whether stall triggers reliably and how quickly after climb input.

3. Recovery trial.
   - Method:
     - After stall, point nose down and avoid over-rotation.
     - Repeat 5 times.
   - Record:
     - approximate recovery time until controllable powered flight resumes.

4. Life/respawn loop trial.
   - Method:
     - 2-player round, deliberate kill exchanges.
   - Record:
     - life countdown behavior, perceived respawn delay, safe spawn spacing.

5. Input flow trial.
   - Method:
     - Repeat seat setup and match start several times.
   - Record:
     - friction points in assigning seats and starting rounds.

## Data capture template

Use this compact template per run:

- Run ID:
- Players active:
- Takeoff window (s):
- Stall trigger condition observed:
- Recovery time (s):
- Respawn delay feel (short/medium/long):
- Setup friction notes:
- Any mismatch vs prototype:

## Definition of done for parity pass

- Flight feels consistent with original startup, takeoff, stall, and recovery loop.
- Match setup supports active/inactive seats with clear start behavior.
- Default round mode is life-based elimination with 10 starting lives.
- Findings are documented and traceable to at least one emulator session log.
