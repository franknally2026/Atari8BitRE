# River Raid

**Title**: River Raid
**Publisher**: Activision
**Year**: 1982
**Author**: Carol Shaw
**Platform**: Atari 8-bit (400/800/XL/XE)
**Format**: 8 KB ROM cartridge, mapped at `$A000`-`$BFFF`

## Status

| Step                              | Status        |
|-----------------------------------|---------------|
| Raw disassembly (`riverraid.s`)   | ✅ Round-trips |
| Doc-mode disassembly (`riverraid_doc.s`) | ✅ Round-trips |
| File-level architectural comment  | ✅ Complete   |
| Cold-start annotation             | ✅ Complete   |
| Main-loop prologue + state dispatch | ✅ Complete |
| Object-update inner loop          | ✅ Complete   |
| Scene-timer dispatch ($A33F-$A3B8) | ✅ Annotated  |
| HUD refresh ($A3BC-$A3E8)         | ✅ Annotated  |
| Collision dispatch ($A3E9-$A4DF)  | ✅ Annotated  |
| Kill-enemy / score ($A4DE-$A547)  | ✅ Annotated  |
| BCD score + bonus-life + SFX ($A547-$A5B6) | ✅ Annotated |
| Missile-shape select ($A5B7-$A606) | ✅ Annotated |
| Player horizontal pos ($A607-$A671) | ✅ Annotated |
| Console-key debounce ($A673-$A6DD) | ✅ Annotated |
| Gameplay scheduler ($A6DE-$A72A) | ✅ Annotated |
| River-bend / scene cycle ($A72B-$A7FA) | ✅ Annotated |
| Smooth-scroll river edge ($A7FB-$A825) | ✅ Annotated |
| Player-lane / collision ($A826-$A96A) | ✅ Annotated |
| Mid-cycle decoration sprite ($A96C-$A9D6) | ✅ Annotated |
| HUD fuel countdown / score tick ($A9D7-$AA79) | ✅ Annotated |
| Sprite blit triplet ($AA7A-$AB7B) | ✅ Annotated |
| Per-frame Y-advance + row scroll ($AB7C-$ABF2) | ✅ Annotated |
| Spawn dispatcher ($ABF3-$AD36) | ✅ Annotated |
| Slot commit + bridge entry ($AD37-$ADCC) | ✅ Annotated |
| Roving-enemy entry ($ADCD-$AE93) | ✅ Annotated |
| Loop tail ($AE99-$AF57) | ✅ Annotated |
| Helper subroutines ($AF5B-$B295)  | ✅ Annotated (16 helpers, 3 with corrected names) |
| IRQ handler ($B485)               | ✅ Complete   |
| VBI handler ($B2A5)               | ✅ Complete   |
| DLI handler ($B500-$B72A)         | ✅ Complete   |
| Data tables ($B48D-$B4FF, $BAAF-$BBF1) | ✅ Each table annotated with index + value semantics |
| Sprite-shape tables (L_BEEE/$BF2E/$BF9E/$BFB6) | ✅ ASCII-art rendered inline |
| Cart trailer ($BFFA)              | ✅ Complete   |

## Runtime captures

`runtime_snapshots/` contains state dumps at four attract-mode
milestones (boot60, attract120, attract240, attract480).  Each
`.txt` file dumps:

- Zero-page `$00`-`$FF`
- OS shadow vectors `$0200`-`$022F`
- Score-row playfield `$0250`-`$028F`
- Object array `$0500`-`$05FF` (11 slots × 4 fields)
- Player 0 P/M buffer `$0800`-`$08FF`
- Display list `$3F00`-`$3FB7`

`.bmp` files alongside are pixel captures of the screen at the
same moments (gitignored — copyrighted in-game footage).

Use `capture_runtime.py` to regenerate.  Requires the AltirraSDL
build at `~/git/AltirraSDL/build/linux-release/...` with `mem_read`
support (commit `c0b85d4` or later on AltirraSDL's testmode branch).

## Byte-identity

Reassembling `riverraid_doc.s` produces a binary with SHA256:

```
dc55bef6fa336003772643e68b9bfade7155ff4dde1aad814e1cf56ad818805f
```

This matches the original `River Raid.bin` byte-for-byte.

## Files (not all committed)

| File                       | Source     | Purpose |
|----------------------------|------------|---------|
| `River Raid.bin`           | not committed | Original ROM (8192 bytes, bring your own) |
| `RiverRaid.car`            | not committed | CAR-wrapped version (header has stale checksum — use the .bin) |
| `riverraid.s`              | committed  | Raw disassembler output (3363 lines) |
| `riverraid_doc.s`          | committed  | Hand-annotated source (4961 lines) |
| `symbols.inc`              | symlink → `../../tools/symbols.inc` | Hardware equates |
| Screenshots (*.bmp/jpg)    | not committed | Reference frames (copyrighted in-game footage) |

## How to reproduce

From this directory, assuming the original `River Raid.bin` is in
place:

```bash
# Plain disassembly
python3 ../../tools/disasm.py "River Raid.bin" A000 > riverraid.s
mads riverraid.s -o:check.bin
cmp "River Raid.bin" check.bin     # must report no output

# Doc-mode disassembly (symbolic hardware operands + cart-trailer ABI)
python3 ../../tools/disasm.py --doc "River Raid.bin" A000 > riverraid_doc.s

# Doc-mode + per-ROM symbol table (named entry points, helpers, sections)
python3 ../../tools/disasm.py --doc --labels labels.csv \
    "River Raid.bin" A000 > riverraid_doc.s
mads riverraid_doc.s -o:check.bin
cmp "River Raid.bin" check.bin     # must report no output
```

The disassembler itself is fully game-agnostic.  All River-Raid-specific
symbol renames live in `labels.csv` (`addr_hex,name` per row).  Other
games would supply their own CSV.

## Notes

### CAR file checksum

`RiverRaid.car` has a stale header checksum (claims `0x6e601d81`
but the actual byte sum is `0xd0c80`).  Altirra rejects it
without `--cartmapper 1`.  The 8 KB payload itself matches the
`.bin` byte-for-byte.

### Loading into Altirra

```
AltirraSDL --cartmapper 1 --cart "River Raid.bin"
```

**Argument order matters**: `--cartmapper` must come *before*
`--cart` (the CLI parser captures the mapper at the moment it
sees `--cart`).

### Game architecture summary

- Cart entry at `$A000` (`cart_init`).
- DLI handler at `$B500` (`dli_handler`) — runs ~120× per frame
  for the gameplay raster and bottom status bar.
- VBI handler at `$B2A5` (`vbi_handler`) — drives all 4 POKEY
  voices for engine drone, collision warning, explosion noise,
  and score-tick beeps.  Also handles per-frame counters.
- IRQ handler at `$B485` (`irq_handler`) — 5 instructions long;
  defuses POKEY IRQs by zeroing IRQEN.  The cart drives sound
  from VBI and never lets POKEY IRQ fire.
- Object array at `$0500`-`$05FF` — 11 entries per slot, indexed
  by X (0-10).  Per-slot fields at `$0500,x` (type), `$0516,x`
  (column position), `$0521,x` (flags).
- Custom 60-char font copied from `L_BB70` to `$1000`.
- Display list at `$3F00`, region-aware (NTSC vs PAL tails
  selected via `$D014` read at boot).
- Player-missile graphics at `$0800` (PMBASE = `$08`).
- Score is BCD at zero-page `$61`-`$65` with display copies at
  `$66`-`$69` for the DLI to consume.

For full structural details, see `riverraid_doc.s`'s top-of-file
narrative.
