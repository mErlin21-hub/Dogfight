# Dogfight Arena

Clean-room remake of the Dogfight-style local multiplayer biplane combat brief.

## Current state

- Reference ADF unpacked and mined for tuning clues.
- First flight physics prototype lives in `PhysicsPrototype/`.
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