# Phase 0 Findings: Dogfight Simulator ADF

## What was extracted

- Disk image is a bootable AmigaDOS DD 880 KiB ADF named `Back2Roots`.
- Contents after unpacking:
  - main executable: `Back2Roots/1`
  - readme: `Back2Roots/Dogfight.doc`
  - startup sequence and icon metadata
- The main binary is a loadseg-able Amiga executable, not an AMOS runtime signature.
- `hunktool info` reports one short code segment and one large data segment:
  - CODE: `0x020c`
  - DATA: `0xd3d8`

## Useful reference facts from the readme

- Supports up to 4 players simultaneously.
- Runs at 50 frames per second.
- Uses four-channel sound.
- Basic flight loop:
  - fire starts runway acceleration
  - rotate left/right to take off once speed builds
  - too much climb slows the engine and causes a stall
  - stall recovery requires pointing straight down and regaining speed
- Match rule in the original: each player starts with 10 lives, last player alive wins.
- Controls were selected with F1-F4, with F5 to start.

## What did not pan out yet

- The deeper disassembly pass failed because the local `hunktool` / `machine68k` combo is incompatible in this environment.
- `strings` on the executable did not surface any readable tuning data beyond binary noise.

## Deeper binary clues

- The executable is only 524 bytes of code plus a 54,232-byte data hunk.
- The code hunk disassembles as a loader/unpacker stub rather than gameplay logic.
- It allocates memory with Exec calls, iterates hunk types, and handles the standard Amiga hunk markers for code, data, BSS, relocations, and end blocks.
- The main data hunk is high-entropy, uses all 256 byte values, and does not contain obvious plaintext or common embedded signatures like `M.K.`, `FORM`, or `ILBM`.
- The structure strongly suggests the shipped game payload is packed or compressed inside the data hunk and expanded at runtime.
- The unpacker itself looks custom rather than a stock archive format: it decodes a backward bitstream, uses 2-bit control codes, and branches into literal runs or backreferences with length classes based on the table bytes `09 0a 0b 0b`.
- There is also a 7-bit / 3-bit extension path for longer matches, which is a useful fingerprint if we try to match this against known Amiga depackers later.

## Decoded payload

- The custom depacker now decodes the packed hunk into a 68,240-byte blob.
- `file` identifies the decoded blob as generic `data`, not a second obvious Hunk executable or a standard archive/image/module format.
- The decoded blob still does not surface any obvious `FORM`, `ILBM`, `8SVX`, `M.K.`, `HUNK`, or `PK\x03\x04` signatures.
- That makes the first-stage output look like game resource data rather than code, while still confirming the unpacker path is real and reproducible.
- Mining the decoded blob shows repeated internal clusters around offsets like `0x242`, `0x6ce`, `0x719`, and `0x804`, but the byte patterns still read like custom-encoded resource data rather than a standard container.
- Windowed entropy stays high overall, with only shallow valleys, which is more consistent with packed graphics or sound tables than with plain text or an easily carved archive.
- A few short alphabetic runs appear in the blob, but they mostly look like repeated data motifs, not human-readable labels.

## Working interpretation

- This is a native 68k game binary with a tiny loader stub plus a packed payload.
- The readme is already enough to anchor the first prototype: 50 fps cadence, runway takeoff opening, stall-on-low-speed, and 4-player free-for-all.
- The binary hides the game assets in compressed form, and the first-stage unpacked payload still appears to be a resource blob rather than runnable code.
- The next useful reverse-engineering step would be either matching the unpacker to a known Amiga depacker family or mining the decoded blob for subresources if we need more authenticity.

## Next action

1. Build a one-plane SpriteKit flight prototype with gravity, thrust, rotation, and stall recovery.
2. Use the readme facts as the first tuning baseline.
3. If more authenticity is still needed, identify the depacker family from the 2-bit control / 9-10-11-11 length signature, then mine the decoded blob for sprite, map, or audio subresources.
