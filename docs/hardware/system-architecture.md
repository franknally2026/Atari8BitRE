# System architecture

Top-level overview of the Atari 8-bit family: chip complement, clock
relationships, address map, and model-by-model differences.  This is
the "if you read one document, read this one" reference for orienting
yourself before annotating any code.

## Chip complement

Every machine in the family is built around the same four custom
chips plus a 6502 CPU:

| Chip   | Role                                                          |
|--------|---------------------------------------------------------------|
| 6502B  | CPU, ~1.79 MHz NTSC / ~1.77 MHz PAL.                          |
| ANTIC  | Programmable DMA controller for display generation.           |
| CTIA/GTIA | Video output, sprites, triggers, console keys.             |
| POKEY  | 4-channel audio, serial port, keyboard scan, paddle counters. |
| PIA 6520 | Joystick I/O.  On XL/XE Port B doubles as MMU.              |

CTIA was the early variant in 400/800 (no GTIA special modes 9/10/11).
GTIA replaced it in late 800s and all XL/XE.  FGTIA is the PAL-only
variant with slightly different colour-burst behaviour.

## Clock relationships

```
Master clock (NTSC)         3.579545 MHz  (≡ NTSC chroma subcarrier)
Master clock (PAL)          3.546894 MHz
Pixel clock                 master / 1
Color clock                 master / 1
CPU clock                   master / 2  → ~1.79 MHz NTSC / ~1.77 MHz PAL
Scanline                    228 colour clocks = 114 CPU cycles
Frame, NTSC                 262 scanlines @ 59.94 Hz
Frame, PAL                  312 scanlines @ 49.86 Hz
```

The CPU and ANTIC share the bus.  ANTIC asserts the 6502's HALT line
(RDY) when it needs the bus for a DMA cycle.  This is invisible to
the program — instructions take the cycles they would normally take,
just sometimes inserted between other DMA fetches.  Heavy display
modes (mode 2 + P/M DMA + horizontal scroll) can leave the CPU with
**under 10 cycles per scanline**; in worst cases (mode 2 + LMS row +
P/M + HSCROL all on the same scanline) the CPU gets 0 cycles.

## Address map

Common to every model in the family:

```
$0000-$BFFF   RAM (size and aperture varies by model)
$C000-$CFFF   OS or RAM (XL/XE: PIA Port B selects)
$D000-$D0FF   GTIA           (16 registers + mirrors)
$D100-$D1FF   reserved / PBI device area
$D200-$D2FF   POKEY          (16 registers + mirrors)
$D300-$D3FF   PIA            (4 registers mirrored 64×)
$D400-$D4FF   ANTIC          (16 registers + mirrors)
$D500-$D5FF   Cartridge control (CCTL) — banks, identifiers, RTC
$D600-$D7FF   PBI device area
$D800-$FFFF   OS ROM         (or RAM on XL/XE if PIA Port B says so)
$8000-$9FFF   Right cartridge (400/800 only)
$A000-$BFFF   Left cartridge  (all models)
```

The 6502 IRQ/NMI/RESET vectors at `$FFFA`-`$FFFF` are part of the OS
ROM.  Reset jumps through `$FFFC`/`$FFFD`; NMI through `$FFFA`/`$FFFB`
(which the OS dispatches to VDSLST / VVBLKI / VVBLKD or system-reset
based on which NMIST bit is pending); IRQ/BRK through `$FFFE`/`$FFFF`
(dispatched to VIMIRQ then to a specific source vector based on POKEY
IRQST bits).

### Why so many mirrors

Each chip decodes only the low bits of its address range:

- GTIA decodes the low 5 bits → 32 register positions visible × 8
  copies in `$D000`-`$D0FF` (the chip is "address-decoded" only at
  the page level; the rest is decode within the chip).
- POKEY decodes the low 4 bits → 16 register positions visible
  with mirrors.
- PIA decodes the low 2 bits → 4 register positions, mirrored 64
  times across `$D300`-`$D3FF`.
- ANTIC decodes the low 4 bits → 16 register positions, with mirrors.

This matters for self-modifying code, copy-protection schemes, and
any time you see an instruction address `$D3F2` (it's PIA $D302 —
PACTL).

## Model variants

### 400 / 800

- 16 KB - 48 KB RAM (typically 48 KB after upgrade).
- CTIA (early) or GTIA (late).
- Right cartridge slot present.
- No PIA Port B banking — Port B is genuinely four extra joysticks.
- OS-A NTSC (CRC32 `C1B3BB02`) or OS-B NTSC (CRC32 `0E86D61D`).
- ANTIC NMIST bit 5 reports system-reset NMI (**this bit only
  works on 400/800**; XL/XE wire reset to a different signal).

### 1200XL / 600XL / 800XL

- 64 KB RAM.
- GTIA (no CTIA in this generation).
- PIA Port B is the MMU — see "PIA Port B banking" below.
- Internal BASIC ROM that maps over `$A000`-`$BFFF` when PIA Port B
  bit 1 says so.
- OS at `$C000`-`$CFFF` + `$D800`-`$FFFF` (`$D000`-`$D7FF` is the
  hardware register window).
- OS revision 2 (CRC32 `1F9CD270`) on most 600XL/800XL machines.

### 130XE

- 128 KB RAM.  Banking via PIA Port B bits 2-3 (selects one of 4
  16 KB banks visible in the `$4000`-`$7FFF` window), bit 4 (CPU
  sees ext), bit 5 (ANTIC sees ext).
- ANTIC can be banked independently of CPU — a popular trick is
  "ANTIC sees a different memory region than the CPU" for tear-free
  scrolling.

### XEGS

- Functionally an 800XL with a keyboard that detaches and
  XEGS-specific keyboard scanning via TRIG2.
- Often shipped with a "Missile Command + BASIC C" 32 KB cart
  (CRC32 `D50260D1`).
- OS revision 4 (CRC32 `1EAF4002`) on XEGS-with-keyboard models.

### 5200 SuperSystem

- Console variant — same custom chips, very different I/O.
- GTIA at `$C000`-`$CFFF`, POKEY at `$E800`-`$EFFF`.  No PIA.
- See [5200.md](5200.md) for the full layout shift.

## PIA Port B banking (XL / XE)

On XL/XE models, PIA Port B at `$D301` is the **memory management
unit**.  The bits are mostly active-low ("1 = use RAM, 0 = use ROM"):

```
Bit  Name           Effect when bit = 1
---  -------------  ----------------------------------------
0    OS_ROM_EN      OS ROM at $C000-$CFFF + $D800-$FFFF
                    (0 ⇒ RAM beneath OS)
1    BASIC_DISABLE  RAM at $A000-$BFFF (inverted!)
                    (0 ⇒ internal BASIC enabled,
                     1 ⇒ RAM here, internal BASIC off)
2    BANK_BIT_0     130XE ext mem bank select bit 0
3    BANK_BIT_1     130XE ext mem bank select bit 1
4    CPU_EXT_DIS    Main CPU sees ext mem
                    (1 ⇒ ext mem visible to CPU at $4000-$7FFF)
5    ANTIC_EXT_DIS  ANTIC sees ext mem
                    (1 ⇒ ext mem visible to ANTIC at $4000-$7FFF)
6    (reserved)     1200XL: LED 1.  Else: unused.
7    SELF_TEST_EN   Self-test ROM at $5000-$57FF
                    (0 ⇒ self-test ROM exposed)
```

Common configurations:

- `$FD` (all bits set except bit 1): RAM under BASIC, OS ROM active,
  no self-test.  Default after OS startup.
- `$FF`: same but BASIC also disabled.
- `$FE`: BASIC enabled (the rare case of bit 1 = 0).
- `$80`: self-test exposed.  Used by diagnostics; do not write
  unless you know `$5000`-`$57FF` won't surprise you.

**Sequence sensitivity**: on Ultimate1MB (and some clones) PORTB
writes are interpreted as state transitions, not absolute values.
Going from `$FD` to `$FE` is not always the same as going from
`$FF` to `$FE` — the intermediate state of bit 4 can flip ext-mem
visibility.  See [internal-devices.md](internal-devices.md) for
the full anomaly description.

## OS shadow vectors

Page 2 (`$0200`-`$02FF`) holds OS-defined indirection vectors and
shadow copies of hardware registers.  The cart and the OS both read
and write these.  The most important for reverse engineering:

```
$0200/01  VDSLST   DLI handler                 (NMI dispatched here)
$0210/11  VTIMR1   POKEY timer 1 IRQ
$0212/13  VTIMR2   POKEY timer 2 IRQ
$0214/15  VTIMR4   POKEY timer 4 IRQ
$0216/17  VIMIRQ   immediate IRQ entry         (all maskable IRQs)
$0218/19  CDTMV1   countdown timer 1 value (16-bit)
$021A/1B  CDTMV2   countdown timer 2 value
$021C/1D  CDTMV3
$021E/1F  CDTMV4
$0220/21  CDTMV5
$0222/23  VVBLKI   immediate VBI               (right at start of VBLANK)
$0224/25  VVBLKD   deferred VBI                (after stage 1)
$0226/27  CDTMA1   countdown-timer-1 expire JSR
$0228/29  CDTMA2
$022A     CDTMF3   timer 3 flag (not vector)
$022C     CDTMF4   timer 4 flag
$022E     CDTMF5   timer 5 flag
$022F     SDMCTL   shadow of DMACTL
$0230/31  SDLSTL/H shadow of DLISTL/H
$0232     SSKCTL   shadow of SKCTL
$0234     LPENH    shadow of PENH
$0235     LPENV    shadow of PENV
$0236     BRKKY    BREAK key handler
$0238     VPIRQ    XL/XE PBI IRQ (RPIRQ)
$0240     DFLAGS   disk bootstrap flags
$0244     COLDST   cold start flag
$026F     GPRIOR   shadow of PRIOR
$0270-77  PADDL0-7 shadows of POT0-7
$0278-7B  STICK0-3 shadows of joystick port readings
$027C-83  PTRIG0-7 shadows of paddle triggers
$0284-87  STRIG0-3 shadows of stick triggers
```

Knowing this layout is essential for understanding any cart's
initialisation code: STA `$0200` is almost always the DLI install,
STA `$0216` is the IRQ install, STA `$0222` is the immediate VBI
install.  See [pia-sio.md](pia-sio.md) for the SIO Device Control
Block at `$0300`-`$030B`, and [register-map.md](register-map.md)
for the full chip-side register map.

## Key timing constants

Numbers that come up repeatedly in code:

- `$78` (= 120, VCOUNT value) = scanline 240 NTSC ≈ start of VBLANK.
- `$50` (= 80) = scanline 160 ≈ middle of visible playfield.
- `$3F` (= 63) = scanline 126 ≈ end of HUD strip in many games.
- `$28` (= 40) = POKEY divisor for standard 19,200 baud SIO.
- `$80` (= 128) HPOS = horizontal center.  Narrow PF = `$40`-`$BF`,
  normal `$30`-`$CF`, wide `$22`-`$DD`.

## Where to read next

If you're decoding a specific subsystem, jump to:

- **A DLI or display list**: [antic.md](antic.md).
- **A P/M-graphics-heavy game**: [gtia.md](gtia.md).
- **Audio / cassette code**: [pokey.md](pokey.md).
- **A title that talks SIO**: [pia-sio.md](pia-sio.md).
- **An init sequence that writes `$D5xx`**: [cartridges.md](cartridges.md).
- **Anything 5200**: [5200.md](5200.md) (memory map shifts everything).

## Provenance

Numbers and behaviour verified against the Altirra Hardware Reference
Manual (Avery Lee, 2024-09-21 edition, 496 pages), the AltirraSDL
emulator source code, and the official Atari OS listings.  Mark
anything beyond those sources with `(inferred)` until verified.
