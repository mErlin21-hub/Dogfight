# Project Brief: "Dogfight Arena" — Modern Multiplayer Biplane Combat

## Context for the agent

This is a clean-room reimplementation inspired by the *gameplay mechanics* of a
1994 Amiga freeware game called "Dogfight Simulator" (by Dan Rhodes) and its
genre siblings ("Biplane Duel," "Flyers," "Highflyers"). No original code,
art, audio, or text from those games is being used or referenced as source —
only the general game design (which is not copyrightable). Build everything
— code, art, sound — from scratch.

**Goal:** a same-screen local multiplayer biplane dogfighting game for up to
4 players, with simple gravity/thrust flight physics, single-hit kills,
free-for-all scoring, and match lengths of 3-10 minutes. Modernized visuals
and audio, but the core feel must stay arcade-simple and immediately
learnable — a "5 seconds to understand, a lifetime to master" party game,
not a flight sim.

## Target platforms

Single Xcode project, universal app:
- iPadOS (primary target — shared-screen, room for 4 players)
- tvOS (excellent shared-screen use case; controller-first UX already native)
- macOS (Catalyst or native SwiftUI/AppKit hybrid)
- iOS (iPhone) — support 1-2 players via touch, since screen space limits more

Ship as a single App Store listing, universal binary, Apple Silicon Mac +
tvOS + iOS/iPadOS.

## Core gameplay spec (the "same logic, physics, fun" part)

**Flight model** — this is the heart of the game, get it right first:
- Gravity constantly pulls the plane down
- Thrust key/button accelerates in the direction the plane is currently facing
- Plane rotates via left/right input (rotation rate should feel "floaty" —
  planes bank and drift, they don't turn on a dial)
- Stalling: below a minimum airspeed while climbing, the plane loses lift
  and noses into an uncontrolled dive — this creates the signature
  "did I climb too aggressively" tension
- No auto-leveling, no assists — the skill ceiling comes entirely from
  mastering momentum and stall recovery

**Match structure:**
- Single screen, all 4 players' planes visible simultaneously at all times
  (no camera splitting, no individual viewports — camera frames the whole
  playable arena statically or with gentle zoom-to-fit)
- Free-for-all: every player's plane is a distinct color, no teams
- Guns only — no bombs, no ground targets, no pickups. Keep it pure
  dogfighting
- One-hit elimination: any bullet hit destroys a plane instantly
- Destroyed players respawn after a short delay (2-3s) at a random safe
  location, away from other players
- Score = kills. First to N kills wins, or highest score when a time limit
  expires (support both modes, configurable in a pre-match menu)
- Optional: a screen-edge wraparound (fly off top, appear at bottom, etc.)
  to keep the arena feeling infinite despite being single-screen

**Controls:**
- Design for a physical controller per player as the primary input
  (rotate = left stick or d-pad, thrust = one button, fire = another button)
- On iPad/iPhone without controllers connected, support up to 2 players via
  split on-screen touch zones (left half / right half of screen, each with
  a minimal thrust+rotate+fire touch layout) — don't try to cram 4 touch
  zones onto one screen, it won't be playable
- tvOS and Mac should assume Bluetooth/MFi game controllers for full 4-player
  matches — this is the intended "best" way to play the game

## Technical architecture

- **Swift + SwiftUI** for menus, lobby, settings, game-over screens
- **SpriteKit** for the actual gameplay rendering and physics — SpriteKit's
  built-in physics body/gravity/velocity system maps directly onto the
  flight model described above, and it's the least amount of custom engine
  code needed to hit this scope. (Do not reach for Metal/custom renderer
  unless SpriteKit's performance genuinely can't hit 60fps with 4 planes +
  bullets + particles on the oldest supported device — it will be fine.)
- **GameController framework** for multi-controller input — this is the
  backbone of the whole multiplayer experience, prioritize getting solid
  multi-controller detection/assignment working early
- **Game Center** (optional, phase 2) for online leaderboards only — this
  is a local-multiplayer party game, not a netcode project; don't build
  online play unless explicitly asked later
- Universal SwiftUI app target with platform-conditional code
  (`#if os(tvOS)`, etc.) only where truly necessary — keep shared game logic
  in a platform-agnostic Swift package/module, with thin per-platform shells
  for input and menu chrome

## Visual & audio direction

- Improved but still simple, high-contrast, readable-at-a-glance graphics —
  think "flat vector/cartoon" rather than photorealistic. Cartoony was a
  named requirement.
- Each plane's color must be instantly distinguishable at a glance (colorblind-
  safe palette — don't rely on red/green alone to distinguish players)
- Simple particle effects for explosions/engine trails, procedurally
  generated or hand-authored — no licensed assets
- Original chiptune-adjacent or simple synth soundtrack and SFX — build or
  commission, don't reuse anything from the original game's MOD file or any
  other source

## Phase 0: Extracting reference data from the original ADF

I will supply the original `Dogfight Simulator v1.2B (1994)(Rhodes, Dan)(FW).adf`
disk image alongside this brief. Do not use any of its code, art, or audio in
the final product (see "What NOT to do" below) — the sole purpose of this
phase is to extract *reference numbers and behavior* that make the new game's
physics feel authentic, rather than guessing at tuning values from scratch.

Treat this as a research/tuning-reference step, not an asset pipeline.

**Steps:**

1. **Unpack the disk image.** Use `amitools` (`pip install amitools`):
   ```
   xdftool dogfight.adf list
   xdftool dogfight.adf unpack ./extracted/
   ```
   This should surface the executable, a `Dogfight.doc` readme, and likely a
   ProTracker `.mod` sound file and separate graphics/sprite data files.

2. **Identify the executable format** before attempting anything else:
   - Check the first bytes for standard Amiga Hunk format markers vs. an
     AMOS runtime signature (AMOS-compiled executables bundle an interpreter
     and are structurally very different from native 68k code).
   - `amitools`' `hunktool` can inspect Hunk-format executables directly.
   - Given this was a solo hobbyist 1994 release, AMOS is a reasonably likely
     guess, but confirm rather than assume.

3. **If it's AMOS:** this is the good case — AMOS bytecode is much closer to
   source than native assembly. Look into community AMOS-to-source
   reconstruction tools (search "AMOS decompiler" on the English Amiga Board
   forums — eab.abime.net) to get readable-ish logic for the flight and
   collision code specifically.

4. **If it's native 68k:** load the extracted executable into Ghidra
   (has solid M68k support) and let it auto-analyze. Don't aim for a full
   clean disassembly — just look for:
   - A small number of tight loops updating position/velocity per frame
     (this is the physics tick — the constants added/multiplied here are
     the gravity, thrust, and drag values we want)
   - Comparison/branch logic around a velocity threshold (this is almost
     certainly the stall condition)

5. **Extract whatever is trivially extractable regardless of format:**
   - Any embedded plaintext strings in the executable (`strings` on the
     extracted binary) — hobbyist games from this era often leave debug
     text, control hints, or scoring rules in plain ASCII
   - The `.mod` audio file, if present, is directly playable in any modern
     tracker/MOD player — useful for understanding tempo/pacing even though
     we won't reuse the audio itself
   - Sprite/graphic data, if isolable — even just to look at frame count and
     rough proportions of the plane sprite for silhouette reference, not for
     reuse

6. **Produce a short findings note** (a markdown file is fine) summarizing
   whatever was recoverable: approximate gravity/thrust/drag ratios, stall
   threshold behavior, bullet speed relative to plane speed, frame rate
   assumptions (PAL Amiga = 50fps, worth confirming which this targets).
   Feed these as concrete starting values into the "Core gameplay spec"
   physics section above, replacing the qualitative "floaty" description
   with real starting constants to tune from.

If extraction turns out to be a dead end (encrypted/packed executable,
corrupted disk image, etc.), don't sink more than an hour or two into it —
fall back to iterating on the qualitative physics description by feel by
hand. The reverse-engineering is a nice-to-have shortcut for authenticity,
not a blocker for the project.

## Suggested build order (milestones)

1. **Reference-lock prototype at 50fps cadence** — one plane on Mac,
  fixed-step update that emulates PAL-era timing, runway acceleration,
  takeoff threshold behavior, stall on low-speed climb, and nose-down
  recovery. This is now explicitly validated against the original readme
  behavior and live emulator observations.
2. **Pre-match flow parity (keyboard first)** — implement player slots
  equivalent to F1-F4 assignment, include an explicit inactive slot state
  ("Out to Lunch" equivalent), and start-match action parity (F5-like).
3. **Combat loop parity** — add bullets, one-hit kills, per-player life pool
  (default 10), respawn delay, and last-player-alive round win condition.
  Keep kill-limit/time-limit as optional modern modes after parity is stable.
4. **2-player tune pass before scale-up** — validate readability and control
  feel with two simultaneous aircraft first, then tune runway length,
  acceleration curve, stall threshold, and recovery timing.
5. **Scale to 4-player local** — GameController assignment UI, then full
  4-plane free-for-all with the same physics constants and spawn safety rules.
6. **Platform shells** — iPadOS/tvOS/macOS first for true same-screen local
  multiplayer; iPhone remains a reduced 1-2 player variant with touch fallback.
7. **Visual/audio polish and packaging** — finalize original assets and UX,
  then App Store/TestFlight prep.

## What NOT to do

- Don't build netcode/online multiplayer unless asked later
- Don't add bombs, ground targets, pickups, or team modes unless asked —
  the brief above is deliberately minimal and that minimalism is the point
- Don't over-engineer the physics into a "realistic" flight sim — floaty,
  arcade-y, slightly janky momentum is a *feature* here, not a bug to fix
- Don't use any assets, sprites, sound files, or code from the original
  1990s Amiga games — everything must be originally created for this project.
  The Phase 0 ADF analysis is for extracting *numeric tuning reference*
  only (gravity/thrust/drag ratios, timing) — treat any actual code, art, or
  audio recovered during that phase as read-only research material, never
  as something copied, adapted, or embedded into the shipping product
