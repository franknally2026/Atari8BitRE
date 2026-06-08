# Atari 8-bit hardware reference

Chip-by-chip and subsystem-by-subsystem documentation of the Atari
400 / 800 / XL / XE / XEGS / 5200 hardware.  Source: Avery Lee's
Altirra Hardware Reference Manual (2024-09-21 edition), the
Altirra emulator source code, and the official Atari OS listings.

## Where to start

If you've never read this material before, the recommended order is:

1. [system-architecture.md](system-architecture.md) — the top-level
   overview.  Memory map, models, OS shadow vectors.
2. [cpu-6502.md](cpu-6502.md) — the CPU.  Interrupt protocol,
   decimal mode, undocumented opcodes.
3. [antic.md](antic.md) — display generation.  Display lists, DLI,
   VBI, P/M DMA.
4. [gtia.md](gtia.md) — video output, sprites, priority, collisions.
5. [pokey.md](pokey.md) — audio, serial port, keyboard, paddles.
6. [pia-sio.md](pia-sio.md) — joysticks, MMU, SIO bus protocol.

## Reference docs

Once oriented, dip into individual docs as needed:

| Document | Topic |
|----------|-------|
| [system-architecture.md](system-architecture.md) | Top-level overview, memory map, OS shadow vectors |
| [cpu-6502.md](cpu-6502.md) | 6502 / 65C02 / 65C816 details, interrupts, undoc opcodes |
| [antic.md](antic.md) | Display list, modes, scrolling, DMA, DLI/VBI |
| [gtia.md](gtia.md) | Video output, players, missiles, priority, collisions |
| [pokey.md](pokey.md) | Audio, serial port, keyboard, paddles, RNG |
| [pia-sio.md](pia-sio.md) | PIA joystick / MMU, SIO bus and protocol |
| [accessories.md](accessories.md) | Controllers, printers, modems, cassette, light pen, XEP80 |
| [cartridges.md](cartridges.md) | Cart port, banking schemes (AtariMax, SIDE, SIC!, etc.) |
| [disk-drives.md](disk-drives.md) | Disk format, protocols, FDC chips, drive-specific quirks |
| [pbi.md](pbi.md) | Parallel Bus Interface devices (MIO, Black Box, 1090) |
| [internal-devices.md](internal-devices.md) | Ultimate1MB, VBXE, APE Warp+, Bit-3 80-col, Covox |
| [5200.md](5200.md) | 5200 SuperSystem differences |
| [register-map.md](register-map.md) | Exhaustive bit-level register reference |
| [appendices.md](appendices.md) | Polynomial counters, disk/tape formats, video models, firmware DB |

## Conventions

- **Hex** uses the `$` prefix (`$D400`) throughout, matching MADS
  assembler convention.
- **Binary** uses the `%` prefix (`%01010101`) when bit-level
  detail matters.
- **Register bit ranges** are written `D7:D5` for "bits 5 through
  7 inclusive".
- **Active-low** signals or bits are called out explicitly.
  When a bit is active-low, "read 0 = pressed" or "INVERTED"
  appears in the description.
- **Inferred** facts (working hypotheses not yet verified against
  the source manual or hardware) are marked `(inferred)` or with
  a trailing `??`.  If you're using these docs to make decisions
  that matter, double-check anything marked uncertain.

## How to extend

If you discover a hardware behaviour not documented here:

1. Verify it against a real machine or against the Altirra
   emulator source.
2. Add it to the relevant chip's doc with a citation (commit
   hash, source file, manual page).
3. If it's broadly applicable (touches multiple subsystems),
   cross-reference from the other docs.

If you find a wrong or ambiguous fact, **don't just delete it**:
record the correction with a brief note explaining what was
wrong (the original came from a primary source, so getting it
wrong is informative).
