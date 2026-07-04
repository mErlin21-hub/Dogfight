# Emulator Observation Log (FS-UAE / vAmiga)

Use one block per run and keep values approximate but consistent.

## Run 001 - FS-UAE live observation
- Date: 2026-07-04
- Emulator config snapshot: FS-UAE 3.2.35, A500 profile, PAL 50 Hz, DF0 mounted to `Dogfight_Simulator_v1.2B_1994_Rhodes_Dan_FW.adf`, windowed 960x720. Repeatable config: `dogfight-fsuae-observation.fs-uae`.
- Players active: 4 slots visible. Setup screen observed with green, red, yellow, and white plane icons. Runtime capture showed all four slots spawned on separate runway bays.
- Seat setup flow notes: title screen advances to a setup screen. F1-F4 cycle each slot's control source. Observed labels include first joystick, second joystick, cursor keys, and keyboard controls using Shift/Z/X. F5 starts, Esc quits from setup. The original doc additionally confirms an inactive slot option for fewer than four players.
- Takeoff window (s): red player lifted off between the early runway frame and the later gameplay frame. Approximate takeoff from start is under 15 seconds with a human player. Other inactive/uncontrolled planes remain on runway and continue to count down lives if they crash or are eliminated.
- Stall trigger notes: not directly measured in this run. Original doc states shallow climb is needed after takeoff, aggressive low-speed climb stalls the engine, and recovery requires pointing straight down until enough speed is regained.
- Recovery time (s): not directly measured in this run.
- Respawn delay feel (short/medium/long): not directly measured. Life counters visibly decrement after deaths; red slot changed from 10 to 09 by the airborne frame, then 07, then 06, indicating repeated deaths/crashes or hits are reflected immediately in the HUD.
- Life countdown verified (Y/N): Y. Runtime frames show per-player bottom counters starting at 10 and decrementing independently.
- Last-player-alive outcome verified (Y/N): N. Manual confirms last player left alive wins; run was stopped before match end.
- Utility keys verified (P pause / Q quit): N. Manual confirms P pauses and Q quits during gameplay; not verified live in this capture pass.
- Visual design observations: static single-screen arena; dark-to-light blue horizontal sky gradient; star field at top; green mountain band just above the ground; bright green ground/runway baseline; small hangar/runway spawn bays at left, center, and right; large white clouds drift across the sky as readable moving clutter/obstacles or visual tension; no camera follow or split-screen.
- HUD observations: no complex chrome. Each player has a large white numeric life counter at the bottom aligned under their approximate spawn/slot area. Player identity is primarily color/icon based.
- Plane readability observations: biplanes are tiny, high-contrast, and color-coded. In flight, the red plane reads clearly at mid-screen against the blue sky. Small white pixels on the plane help orientation.
- Mismatch vs prototype: current prototype already has altitude clamping, bullets, lives, respawn/match code, and a SwiftUI shell, but original parity should prioritize runway starts, bottom life counters, last-player-alive default, setup slot cycling, and a static whole-arena camera before modern kill-limit/time-limit variants.
- Follow-up tuning action: tune first against runway acceleration, takeoff threshold, climb/stall/recovery, and life-elimination flow at 50 fps. Use the FS-UAE config for repeatable visual checks; use manual input for gameplay until macOS Accessibility permits scripted key injection.

## Run 002
- Date:
- Emulator config snapshot:
- Players active:
- Seat setup flow notes:
- Takeoff window (s):
- Stall trigger notes:
- Recovery time (s):
- Respawn delay feel (short/medium/long):
- Life countdown verified (Y/N):
- Last-player-alive outcome verified (Y/N):
- Utility keys verified (P pause / Q quit):
- Mismatch vs prototype:
- Follow-up tuning action:

## Run 003
- Date:
- Emulator config snapshot:
- Players active:
- Seat setup flow notes:
- Takeoff window (s):
- Stall trigger notes:
- Recovery time (s):
- Respawn delay feel (short/medium/long):
- Life countdown verified (Y/N):
- Last-player-alive outcome verified (Y/N):
- Utility keys verified (P pause / Q quit):
- Mismatch vs prototype:
- Follow-up tuning action:
