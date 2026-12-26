# Dogfight Arena

Clean-room remake of the Dogfight-style local multiplayer biplane combat brief.

## Current state

- Reference ADF unpacked and mined for tuning clues.
- Playable macOS original-parity prototype lives in `PhysicsPrototype/`.
- The recovered 50 Hz runway, flight, recovery, projectile, explosion, life, and match flow is integrated with keyboard and game-controller seat assignment.
- Original-flight projectiles follow recovered `0x00c4f710`/`0x00c4fc94` rules: unshifted `0x00C0` nose offset, non-wrapping edge cleanup on the `336 × 256` Bitplane-5 coordinate space (`0xA780 × 0x6F80`). Legacy bullets retain finite travel range and vertical-edge cleanup.
- Bitplane-5 collision layout is recovered (`CLXCON = 0x0410`): the three hangars are solid obstacles during gameplay, while hills, stars, and drifting clouds are non-colliding.
- Runway departure speed and fullscreen input timing are normalized so resizing or waiting cannot grant a persistent speed advantage.
- Airborne planes collide with each other, destroying both without awarding a kill score; runway overlap remains safe.
- Headless 4-player stress tests cover match stability to conclusion, run-to-run determinism, and safe-distance air respawns; legacy respawns now stay above terrain so bullets cannot vanish on spawn.
- The Mac shell opens on a clean-room Amiga-inspired title screen crediting Dan Rhodes and the 1994 original before pilot assignment.
- The Mac shell uses a single local `NSEvent` keyboard monitor, a 60 Hz `MainActor.assumeIsolated` tick with single-publish `frameTick`, and in-place `restart()` (no leaked `AVAudioEngine` instances or responder-chain churn across matches).
- Sprint 3 is signed off: the Mac shell adds live `GCController` connect/disconnect + press-`A`-to-join support, 3-key keyboard layouts (`A/D/W`, `←/→/↑`, `J/L/I`, `F/H/T`), Mac-friendly lobby controls (`1`–`4`, `Space`/`Return`, clickable rows), forgiving hangar hitboxes with upgraded corrugated hangars, and bidirectional **Dynamic Wind** (`-110…+110` units/tick with bullet drift, live gauge, bidirectional windsock, and synced clouds/streaks).
- Sprint 4 (v0.5.0–v0.5.3) adds deterministic physics-aware **AI Bot** pilots (smooth high-altitude play, stall-recovery opportunistic fire, solo/mixed/4-bot demos), **2v2 Team Mode** (`T` in lobby: Blue+Green vs Orange+Purple with friendly-fire/collision protection and combined team scoring/lives), crisp resolution-independent **vector biplanes** (`VectorPlaneRenderer` with spinning/stopped prop tells and team stripes), and persistent `UserDefaults` preferences (`ShellPreferences`).
- Sprint 5 (v0.6.1) adds **Bot Difficulty Tiers** (`EASY`, `NORMAL`, `ACE`), **120 Hz ProMotion frame interpolation** over the exact 50 Hz simulation, a **Balloons & Zeppelins** option toggle (`G` in lobby — works in all normal FFA & 2v2 Team modes, collidable hazards, 5 pts = `+1 LIFE`), and **3 symmetric Arena Maps** (`B` in lobby: Classic Airfield, Twin Peaks Canyon, Open Sea Carrier).
- Sprint 6 (v0.7.0) adds a native **Google TV / Android TV edition** (`AndroidTV/`, `com.cleanroom.dogfighttv`) with full v0.6.1 parity: zero-Gradle Java `SurfaceView` renderer, `SoundPool` audio with all 14 clean-room WAVs and stereo-panned speed-pitched engine loops, Leanback banner/icon, TV remote fallback + up to 4 hot-plugged gamepads, deployed and verified on Philips Google TV. Includes DualSense `Generic.kl` remapping, lock-free input queue, cached gamepad detection, and GPU `lockHardwareCanvas()` rendering (zero ANRs).
- Sprint 7 (v0.8.0) adds a zero-dependency **HTML5 Web Edition** (`web/`) with full feature parity: 50 Hz fixed-step physics + smooth frame interpolation, Web Audio mixer with all 14 clean-room WAVs, keyboard/mouse/4-gamepad controls, accessible `<dialog>` controls guide, `localStorage` preferences, automatic **GitHub Pages** deployment (`https://merlin21-hub.github.io/Dogfight/`), and **itch.io** ZIP + cover art packaging.
- The Mac shell uses a clean-room 26-band copper sky palette with 4 selectable Sky Themes (`V`: Classic Cobalt, Sunset Ace, Storm Front with lightning silhouettes, Night Patrol with glowing tracers & lit hangars), 3 Rules twists (`N`: Standard, Sudden Death 1-life, Dynamic Wind), flight juice (spinning/stopped prop tell, stall puffs, wingtip contrails, cloud-exit wakes, muzzle flashes, debris, micro screen-shake), all four transparent RGBA plane sprites (`plane_0..3.png`), `$000`/`$fe0`/`$f10` explosion flash, `;; PAUSED ;;` / `GAME OVER` overlays with post-match awards and persistent session wins, and a pre-match Mode selector (`M`).
- Bundled clean-room 16-bit 22,050 Hz mono effects match recovered Paula sample durations (the original samples are not distributed), driven by a stereo-panned polyphonic `AVAudioEngine` mixer with 4 distinct speed-pitched engine timbres (`dfx_engine_0..3.wav`, `0x27c - (speed >> 1)`), hangar-clang / mid-air-crunch / last-life stings, winner fanfare (`0x00c4f584`), and a toolbar Mute toggle.
- Engine loops cut silent during prelaunch, stall recovery, crash, and pause; a short generated engine-catch cue confirms returning to normal flight.
- `tools/build_macos_app.sh` installs a single ad-hoc signed `/Applications/Dogfight Arena.app` (with a custom clean-room icon) and writes a portable versioned ZIP to `dist/`.
- `tools/build_android_tv.sh` builds and signs `dist/DogfightArena-TV.apk` without Gradle (with optional `--deploy <ip:port>` for `adb install`).
- `tools/build_web.sh` builds `dist/web/` for GitHub Pages (auto-deployed via `.github/workflows/deploy-pages.yml`), `dist/DogfightArena-Web-itch.zip` (ready for itch.io upload), and `dist/itch-cover-630x500.png`.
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