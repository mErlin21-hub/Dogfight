# Dogfight Arena

Clean-room remake of the Dogfight-style local multiplayer biplane combat brief.

## Current state

- Reference ADF unpacked and mined for tuning clues.
- Playable macOS original-parity prototype lives in `PhysicsPrototype/`.
- The recovered 50 Hz runway, flight, recovery, projectile, explosion, life, and match flow is integrated with keyboard and game-controller seat assignment.
- Projectiles have finite travel range and are removed at the ground/vertical arena edges instead of wrapping vertically.
- Runway departure speed and fullscreen input timing are normalized so resizing or waiting cannot grant a persistent speed advantage.
- Airborne planes collide with each other, destroying both without awarding a kill score; runway overlap remains safe.
- Headless 4-player stress tests cover match stability to conclusion, run-to-run determinism, and safe-distance air respawns; legacy respawns now stay above terrain so bullets cannot vanish on spawn.
- The Mac shell opens on a clean-room Amiga-inspired title screen crediting Dan Rhodes and the 1994 original before pilot assignment.
- The Mac shell uses a clean-room low-resolution sky, terrain, detailed replacement aircraft, cloud, and HUD treatment informed by public v1.2B references.
- Bundled clean-room 8-bit mono effects match recovered Paula sample durations; the original samples are not distributed.
- A short generated engine-catch cue confirms the transition from stall recovery back to normal flight.
- `tools/build_macos_app.sh` installs an ad-hoc signed Finder-launchable app in `~/Applications` and writes a portable ZIP to `dist/` without replacing an existing build.
- Repository commit policy now requires documentation updates and a `VERSION` bump on every commit.

## Key entry points

- `dogfight-remake-brief.md` for the original brief.
- `dogfight-phase0-findings.md` for Phase 0 reverse-engineering notes.
- `dogfight-original-parity-spec.md` for the current original-behavior parity target.
- `reverse-engineering/README.md` for preserved runtime dumps, disassembly notes, and reproduction steps.
- `reverse-engineering/runtime-functions.md` for address-by-address pseudo-code used to translate original runtime behavior into Swift.
- `reverse-engineering/reference-assets.md` for local-only original sound/screenshot reference extraction.
- `tools/generate_cleanroom_assets.py` for regenerated, bundled replacement SFX used by the Mac shell.
- `dogfight-sprint-plan.md` for revised sprint tickets and emulator measurement protocol.
- `emulator-observation-log.md` for capturing vAmiga runtime measurements.
- `PhysicsPrototype/README.md` for the physics prototype run instructions.