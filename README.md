# Atari8bitRE

A workshop for reverse-engineering Atari 8-bit cartridge and tape ROMs:
round-trip disassembly, annotation, and the deep hardware reference
needed to make sense of what you're looking at.

## Layout

```
Atari8bitRE/
├── tools/                       The disassembler and shared assets.
│   ├── disasm.py                 6502 recursive-descent disassembler
│   │                              emitting MADS-syntax assembler source.
│   │                              `--doc` flag pulls in hardware symbols.
│   └── symbols.inc               Generic Atari hardware equates:
│                                  GTIA / POKEY / PIA / ANTIC writes,
│                                  read-side aliases, OS page-2 vectors.
├── docs/
│   ├── hardware/                 Long-form reference docs for every
│   │                              chip and subsystem.  Start here if
│   │                              you don't know what GTIA $D01B does.
│   └── workflow/                 How-to guides: disassembly methodology,
│                                  round-trip verification, byte-identity
│                                  criterion.
└── projects/                    One subdirectory per cartridge/binary.
    └── RiverRaid/                Activision, 1982, 8 KB cart.  First
                                   round-tripped + line-annotated title.
```

Each project subdirectory contains the original binary, the raw
disassembler output, the human-annotated source, and a `symbols.inc`
symlink to the shared file in `tools/`.

## Round-trip workflow

The success criterion for any disassembly here is **byte-identical
reassembly**.  Given an input ROM `original.bin`:

```bash
# 1. Disassemble (default mode — no symbols, plain L_xxxx labels)
python3 tools/disasm.py original.bin A000 > projects/Game/game.s

# 2. Disassemble with hardware symbols + named entry points
python3 tools/disasm.py --doc original.bin A000 > projects/Game/game_doc.s

# 3. Reassemble (from the project dir, where symbols.inc is symlinked)
cd projects/Game
mads game_doc.s -o:game_out.bin

# 4. Verify byte-identity
cmp original.bin game_out.bin    # must report nothing
```

If `cmp` reports any difference, the disassembly is wrong somewhere
and the annotation work is on hold until it round-trips.

See `docs/workflow/disassembly.md` for the long version.

## What lives in docs/hardware

A first-class chip-by-chip reference of the Atari 8-bit family,
covering 400/800/XL/XE and 5200.  These docs exist so that an
annotation comment like

```
sta vdelay        ; VDELAY $D01C: bits 4-7 = "use single-line P/M
                  ;   resolution for player N this scanline"
```

can be written without having to chase the value through three other
references.  Topics covered:

- **System architecture** — CPU clock, bus arbitration, memory map,
  model variants, PIA-driven MMU on XL/XE.
- **CPU (6502 / 65C02 / 65C816)** — flags, decimal mode, IRQ/NMI
  protocol, undocumented opcodes, JMP indirect bug, 65C816 native mode.
- **ANTIC** — display list opcodes (modes 2-F), LMS, fine scrolling,
  DLI / VBI dispatch, WSYNC, GTIA 9++ trick.
- **GTIA / CTIA** — colour encoding, players, missiles, priority
  modes, collisions, modes 9/10/11, console switches.
- **POKEY** — 4-channel audio synthesis, AUDCTL link/hi-pass, serial
  port, keyboard 6×6 matrix, POT counters, IRQ races.
- **PIA 6520 and SIO bus** — joystick I/O, MMU bits on XL/XE, SIO
  protocol, command frames, device IDs, polls.
- **Accessories** — paddle, mouse, light pen, keypad, driving
  controller, XEP80, printers, modems, cassette, MidiMate, Corvus,
  ComputerEyes.
- **Cartridge port and types** — CCTL false-read caveat, AtariMax,
  SIDE, MyIDE, SIC!, Corina, R-Time8, Veronica.
- **Disk drives** — SD / ED / DD formats, Percom block, FDC chips,
  copy-protection anomalies.
- **PBI** — Parallel Bus Interface, MIO, CSS Black Box, 1090, 1400XL.
- **Internal devices** — Ultimate1MB MMU/flash/SDX, VideoBoard XE
  XDL/blitter, APE Warp+, Bit-3 80-column, Covox.
- **5200 SuperSystem** — memory map shift, controller multiplexing,
  keypad scan, CONSOL as output, analog stick power gating.
- **Register reference map** — exhaustive GTIA / POKEY / PIA / ANTIC
  register tables with bits, defaults, gotchas, OS vectors.
- **Appendices** — polynomial counters, disk format CRC, FSK tape
  decoding, NTSC / PAL video, POKEY analog audio, firmware CRC32 list.

## Dependencies

- Python 3.10+ (no external libs)
- [MADS](http://mads.atari8.info/) 2.1+ as the 6502 assembler
- `cmp` (POSIX)

## ROMs and copyright

Commercial cartridge ROMs (e.g. River Raid) are copyrighted by their
publishers.  This repository's `.gitignore` excludes `*.bin`, `*.car`,
and screenshots of in-game footage so they are never committed.  To
work on a title you must supply the ROM yourself — place it in the
corresponding `projects/<Title>/` directory before disassembling.

What lives in version control here is:

- The disassembler tooling (`tools/disasm.py`, `tools/symbols.inc`).
- Annotated assembler source files (`projects/*/`).  These contain
  copyrighted instruction sequences, but they're presented as
  educational annotated source under fair-use principles — the same
  ground that decades of disassembly books like *Mapping the Atari*
  have stood on.  We do not include the raw `.bin`.
- Hardware reference documentation (`docs/`).

If you are the rights holder for a title included here and have
concerns, please open an issue.

## Provenance

The hardware reference was distilled from the
[Altirra](https://www.virtualdub.org/altirra.html) emulator source
(Avery Lee, GPLv2+), the official Atari OS listings, and several
hardware-manual scans.  The disassembler tooling is original to this
project.
