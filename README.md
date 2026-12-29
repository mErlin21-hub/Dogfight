# Dogfight Arena

[![Dogfight Arena — Watch Official Gameplay Trailer on YouTube](web/screenshots/trailer-poster.png)](https://youtu.be/YRV9LZmajlQ)

**[▶ Play Live in Your Browser](https://merlin21-hub.github.io/Dogfight/)** · [Play on itch.io](https://rvandlik.itch.io/dogfight-arena) · [Watch Official Trailer (1080p 60fps)](https://youtu.be/YRV9LZmajlQ) · [Direct Fullscreen Link](https://merlin21-hub.github.io/Dogfight/play.html)

Clean-room remake of the classic 1994 local multiplayer biplane combat game *Dogfight Simulator v1.2b* by Dan Rhodes — rebuilt from scratch with crisp vector graphics, exact 50 Hz fixed-point flight physics, stereo retro audio, and full gamepad support across **Web**, **macOS**, and **Google TV / Android TV**.

## Screenshots

| Classic Airfield (Classic Cobalt) | Twin Peaks Canyon (Balloons & Zeppelin) |
| :---: | :---: |
| ![Classic Airfield](web/screenshots/01-airfield-dogfight.png) | ![Twin Peaks Canyon with Balloons and Armored Zeppelin](web/screenshots/02-canyon-balloons.png) |
| **Open Sea Carrier (Night Patrol · 2v2 · Dynamic Wind)** | **Pilot Assignment Lobby** |
| ![Open Sea Carrier at Night](web/screenshots/03-carrier-night.png) | ![Pilot Assignment Lobby](web/screenshots/04-lobby-setup.png) |

## Features

- **1–4 Players Locally** — Mix keyboard pilots, up to 4 USB/Bluetooth gamepads (hot-plug + press `A` to join), and AI bots in any combination.
- **Authentic 50 Hz Fixed-Point Physics** — Recovered runway acceleration (`+0x0005`), climb-induced stalls, nose-down recovery dives (`vy += 1`, bucket `9`), 2-bullet discipline, forgiving hangar hitboxes, and smooth 60/120 Hz interpolated rendering.
- **3 Symmetric Arena Maps** — *Classic Airfield* (corrugated hangars), *Twin Peaks Canyon* (equal flat-topped mesas), and *Open Sea Carrier* (open steel deck with non-colliding radar control island).
- **Smart AI Bots (`EASY` / `NORMAL` / `ACE`)** — Smooth turn-lock steering, shallow zero-drag climbs, high-altitude zooms, CPA plane + balloon avoidance, and opportunistic stall-recovery fire. Default solo opponent is `EASY` for newcomers.
- **Interactive Flight School & Live Flight Coach (Web)** — 30-second 4-step solo tutorial (`F`: Takeoff → Climb & Dive → Stall & Recover → Pop Balloon) with infinite lives, plus toggleable live above-plane hints (`H`) guiding safe liftoff speed and exact nose-down (`↓`) stall recovery keys.
- **2v2 Team Mode** — Blue + Green vs. Orange + Purple with friendly-fire/collision protection and combined scoring.
- **Barrage Balloons & 3-HP Armored Zeppelins** — Optional toggle (`G`) available in every normal FFA & 2v2 match: dodge collidable hazards or shoot them down for **+1 extra life every 5 points**.
- **Dynamic Crosswind & 4 Copper Sky Themes** — Gradual bidirectional wind (`-110…+110` units/tick) pushing planes, bullets, clouds, streaks, and the animated windsock across *Classic Cobalt*, *Sunset Ace*, *Storm Front* (with lightning silhouettes), and *Night Patrol* (glowing tracers).
- **Stereo Clean-Room Audio** — 14 bundled 16-bit 22,050 Hz WAVs with stereo panning, 4 distinct speed-pitched engine loops (`0x27c - (speed >> 1)`), hangar-clang / mid-air-crunch / last-life stings, and winner fanfare.

## Controls

Each pilot uses only **3 keys** — or plug in up to 4 Bluetooth/USB controllers and press **A / Cross** in the lobby to join.

| Pilot | Steer Left / Right | Thrust & Fire |
| :--- | :--- | :--- |
| **P1 Blue** | `A` / `D` | `W` |
| **P2 Orange** | `←` / `→` | `↑` |
| **P3 Green** | `J` / `L` | `I` |
| **P4 Purple** | `F` / `H` | `T` |

- **Gamepads:** Left Stick or D-Pad to steer · `A` / `Cross` / `R2` / `RT` for thrust & fire · `Start` / `Options` to pause.
- **Lobby Shortcuts:** `F` Flight School (30s tutorial) · `H` Toggle Flight Coach hints · `1`–`4` Cycle pilots · `M` Mode · `B` Map · `G` Balloons & Zeppelins · `N` Rules · `T` 2v2 Teams · `V` Sky Theme · `Space` / `Enter` Start · `P` / `Esc` Pause or return to lobby.

## Platforms & Build Scripts

| Platform | Entry Point | Notes |
| :--- | :--- | :--- |
| **Web Browser** | [`tools/build_web.sh`](tools/build_web.sh) | Builds `dist/web/` for GitHub Pages and `dist/DogfightArena-Web-itch.zip` for itch.io (both auto-deployed via `.github/workflows/deploy-pages.yml` using `butler push`), plus `630×500` cover & `960×240` banner art. |
| **macOS App** | [`tools/build_macos_app.sh`](tools/build_macos_app.sh) | Builds and ad-hoc signs `/Applications/Dogfight Arena.app` (Swift AppKit, 120 Hz ProMotion interpolation, `AVAudioEngine`, `GCController` hot-plug) + portable ZIP in `dist/`. |
| **Google TV / Android TV** | [`tools/build_android_tv.sh`](tools/build_android_tv.sh) | Zero-Gradle Java `SurfaceView` + GPU `lockHardwareCanvas()` + `SoundPool` APK (`dist/DogfightArena-TV.apk`) with TV remote fallback & DualSense `Generic.kl` remapping. Pass `--deploy <ip:port>` to install via `adb`. |
| **Trailer & Animated Cover** | [`tools/build_trailer.sh`](tools/build_trailer.sh) | Native macOS `AVFoundation` renderer (`DogfightTrailerRenderer`) producing `dist/DogfightArena-Trailer-1080p60.mp4` (36 s, 60 fps H.264 + stereo AAC) and `dist/DogfightArena-Cover-Animated.gif` (`630×500`). |

## Clean-Room Notice

This repository contains **no** copyrighted game binaries, ADF images, original sprites, or original Paula audio samples. All graphics and WAV sound effects are regenerated clean-room assets (see [`tools/generate_cleanroom_assets.py`](tools/generate_cleanroom_assets.py)). Local reverse-engineering binaries live exclusively in gitignored `local-reference/`.

Inspired by Dan Rhodes's 1994 Amiga classic *Dogfight Simulator v1.2b*.

## Key Entry Points

- `web/` for the zero-dependency HTML5 Web Edition and GitHub Pages landing page.
- `PhysicsPrototype/` for the Swift physics engine, headless stress tests, and native macOS shell.
- `AndroidTV/` for the native Google TV / Android TV edition.
- `dogfight-remake-brief.md` for the original brief.
- `dogfight-original-parity-spec.md` for the recovered 1994 behavior specification.
- `dogfight-sprint-plan.md` for sprint history and validation notes.
- `reverse-engineering/README.md` for preserved analysis notes and reproduction steps.
- `emulator-observation-log.md` for vAmiga/FS-UAE runtime measurements.
- Repository commit policy requires documentation updates and a `VERSION` bump on every commit.
