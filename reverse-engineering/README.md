# Dogfight Reverse Engineering Notes

This folder preserves the useful original-game reverse-engineering artifacts needed to continue parity work without depending on chat history or temporary files.

## Preserved Artifacts

- `local-reference/dogfight-runtime-region.bin` (gitignored, local-only): carved live runtime code/data block dumped from FS-UAE after the on-disk loader unpacked and jumped into the real game runtime. It is kept locally and intentionally excluded from the public repository.
- `runtime-disassembly-notes.md`: labeled address map, high-signal disassembly findings, and constants already extracted into the Swift prototype.
- `../tools/disassemble_runtime.py`: repeatable Capstone-based disassembly helper for the preserved runtime block.

## Why This Matters

The on-disk executable `extracted/Back2Roots/1` is a valid Amiga loadseg binary, but its code hunk is only `0x020c` bytes and mostly acts as a loader/depacker. The gameplay code appears after runtime unpacking in emulator memory.

The recovered runtime block is the practical source for exact behavior parity. It exposes setup/menu flow, pause/quit handling, the gameplay loop, plane state updates, stall/recovery, collision/ground checks, crash/respawn, and shot spawn logic.

## Dump Provenance

Runtime memory was dumped from FS-UAE using the console debugger path with the original ADF booted. The relevant live block was carved from slow RAM:

- runtime base: `0x00c4e830`
- runtime end: `0x00c5034c`
- size: `0x1b1c` / `6940` bytes
- SHA-256: `a5cbeccc0a51de297df4679641c6f6c03a6400a9ff615886093ded4bfdc732f5`

Full temporary RAM dumps observed during the extraction session:

| Temporary file | Size | SHA-256 | Notes |
| --- | ---: | --- | --- |
| `/tmp/dogfight-ram-000000-100000.bin` | `1048576` | `6089f46a7ee53e1dd0a836cca11eceab268e215cad8371cd9686c86964579123` | Full chip RAM range from debugger dump. |
| `/tmp/dogfight-ram-100000-100000.bin` | `1048576` | `6089f46a7ee53e1dd0a836cca11eceab268e215cad8371cd9686c86964579123` | Duplicate hash in this session, likely empty/unused mirror from debugger command. |
| `/tmp/dogfight-ram-00c00000-080000.bin` | `524288` | `ba8d69f8b2c43aa62c5b4e31564399421c0bed0bb88074e20bf970931166fdb2` | Slow RAM range containing the carved runtime block. |

The repo intentionally keeps the carved runtime block instead of the full RAM dumps to avoid storing large mostly redundant emulator memory images.

## Reproduce Disassembly

From the repository root:

```sh
python3 tools/disassemble_runtime.py
```

To disassemble a specific address span:

```sh
python3 tools/disassemble_runtime.py --start 0x00c4fc94 --size 0xa0
```

The script requires Python 3 and Capstone. In this workspace, Capstone has been available through the local Python environment used for earlier reverse-engineering work.
