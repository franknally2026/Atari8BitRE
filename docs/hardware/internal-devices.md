# Internal devices

Devices that physically install inside the Atari case, typically
taking over the MMU socket, the OS ROM socket, or a motherboard
expansion slot.  These extend the machine's capabilities in ways
external peripherals can't.

## Covox (simple digital audio)

The minimal "external DAC" hack: a latch + R/2R ladder DAC
mapped at one of:

- `$D600`-`$D6FF`
- `$D700`-`$D7FF`
- `$D280`-`$D2FF`

Writes change the unsigned 8-bit sample value at the DAC output.
**Reads are not handled** — there's no way to detect a Covox at
runtime (the latch doesn't respond to reads).  Software must
either be configured for it or probe heuristically.

Sample rate is set by CPU write timing.  Typical: a tight loop
plus VBI synchronisation gives ~15 KHz sample rate.

Multi-channel variants exist: 2 or 4 latch + DAC pairs at adjacent
addresses, with A0 (2-channel) or A1-A0 (4-channel) selecting
which channel.

**4-channel Amiga-mode pinout**: channels 0 + 3 on the left, 1 + 2
on the right.  This matches the Amiga's channel-pairing convention.

## Ultimate1MB (U1MB)

A complete motherboard add-on that replaces the MMU and OS ROM
sockets.  Features:

- 1 MB extended RAM.
- OS / BASIC / Game ROM slots in flash (computer-flashable).
- SDX (SpartaDOS X) cartridge emulation.
- Soft-enable peripherals via the BIOS menu.
- PBI device emulation (Rev 2 CPLD only).

### CPLD revisions

- **Rev 1**: Base feature set.  Flash-upgradable only via external
  programmer.
- **Rev 2**: Adds PBI emulation.  Flash-upgradable via computer.

### Flash layout (4 Mbit / 512 KB)

```
$50000-$53FFF  BIOS (16 KB)         — bootstrap, maps to OS slots
                                      on reset
$58000-$5FFFF  PBI ROM (32 KB)      — 4 × 8 KB banks
$60000-$67FFF  BASIC (32 KB)        — 4 × 8 KB banks
$68000-$6FFFF  Game (32 KB)
$70000-$7FFFF  OS (64 KB)           — 4 × 16 KB OS slots
```

### Flash write protection

UAUX bit 7 enables flash writes.  When enabled, **all
flash-mapped regions** accept writes — there's a single physical
chip, so the chip's autoselect (entered via `$F555` / `$FAAA` in
OS region) affects every region simultaneously.  **CPU reset
during programming or autoselect leaves the BIOS unbootable**
until power-cycled.

### Flash chip types

```
Amic A29040         ($37 / $86)  64K sectors
SST39SF040          ($BF / $B7)  4K sectors
```

Different programming sequences.

**A29040's 64K sector** means you cannot reflash just the PBI ROM
without erasing the BIOS in the same sector.  Flashers must
handle this — typical strategy: read BIOS into RAM, erase entire
sector, write back BIOS + new PBI ROM.

### BIOS at $50000-$53FFF

Boots in XL/XE OS layout:

```
$50000-$50FFF  →  $C000-$CFFF (OS lower half)
$51800-$53FFF  →  $D800-$FFFF (OS upper half)
$51000-$517FF  →  $5000-$57FF (self-test ROM window)
```

BIOS is re-enabled on every reset until explicitly locked out.

### Cold/warm reset detection

```
$D383 bit 7   COLDF — set on power-up, cleared by software for
                      warm reset signalling
```

The BIOS checks this on entry to decide cold-start vs warm-start
behaviour.

### Cartridge control

- **SDX emulation**: 64 × 8 KB banks at `$A000`-`$BFFF` via
  `$D5E0`.  Compatible with SIDE cart bank-switching.
- **Flash banks** of the entire 512 KB mappable via the cart
  window (doubles as the flash-update window).
- Both `$8000`-`$9FFF` and `$A000`-`$BFFF` windows for internal
  cart.  SDX register top bits toggle external cart visibility.
- **CCTL** (`$D500`-`$D5FF`) is always enabled.  TRIG3 is emulated
  when either cart maps `$A000`-`$BFFF`.
- **`$D5E0` overlap caveat**: writes are handled by BOTH U1MB and
  any external cart simultaneously.  This is incompatible with
  SIDE 1 cartridges (writes change SIDE 1 bank even when external
  is supposed to be disabled).  Not an issue if internal cart is
  disabled by BIOS.

### UAUX register ($D381)

```
D7  Flash write enable
D6  SoundBoard decoding (blocks POKEY $D210-$D2FF when set)
D5:D4  VBXE address: 00 = $D640, 01 = $D740, 1x = disabled.
                    Auto-disabled when ranges are needed for I/O RAM.
D3:D0  External signals (no effect on U1MB; labelled S1/S0/M1/M0
        for COVOX / stereo POKEY).
```

### PBI device emulation (Rev 2 CPLD only)

8 KB banked PBI ROM + 0.8 KB I/O RAM.  Uses PDVS bit 0, 2, 4, or
6 (selectable via UPBI register).

```
PBI ROM at $D800-$DFFF, 4 × 2 KB banks:
  $59800, $5B800, $5D800, $5F800

Bank switch via $D1BF.

When PBI enabled, I/O RAM is at:
  $D100-$D1BE  191 bytes
  $D500-$D5BF  192 bytes
  $D600-$D7FF  512 bytes

U1MB's MMU blocks these ranges from activating CCTL or VBXE.
```

### PBI button (for SIDE 2 reset)

Enabled via `$D384` bit 7.  When enabled, the U1MB's pushbutton
suppresses the external `$A000`-`$BFFF` window (so the cart sees
the SIDE 2 reset).  **Must be disabled** for external carts to
work normally.

### Real-time clock

Maxim DS1305 SPI RTC + 96 bytes of non-volatile user storage.
Access via:

```
$D3E2 R  RTCIN
  D3   SDI (serial data in from RTC)

$D3E2 W  RTCOUT
  D2   SDO (serial data out to RTC)
  D1   SCLK
  D0   CE  (chip enable)
```

### RTC driving precautions (6502 timing)

- **Avoid R/M/W on RTCOUT** — the read-modify-write cycle can
  trigger spurious clock edges.
- **Toggle SCLK no faster than every 3rd cycle**.  Two
  consecutive `STA RTCOUT` instructions are too fast.
- After writing SCLK, **wait ≥1 cycle** before reading SDI.
- **First SCLK transition must be ≥7 cycles after CE asserted**.
- **CE inactive ≥7 cycles** before re-asserting.

### 65C816 accelerator interaction

If you have a 65C816 accelerator with fast RAM mode, **disable it
before accessing the RTC** — the fast clock violates the DS1305
timing.  Drop back to stock 1.79 MHz for RTC access, then re-enable.

### Config lock

UCTL bit 7 locks the configuration:

- **BIOS unlocked initially**: I/O RAM + config registers visible,
  BASIC/Game inaccessible.
- **Once locked**: BIOS swaps out, OS/BASIC/Game visible, config
  registers gone.
- **Cannot unlock except by reset.**

### PIA quirk

U1MB reserves `$D380`-`$D3FF` for its own registers, so the
**PIA only responds at `$D300`-`$D37F`** at all times, regardless
of lock state.  Code that tries `$D3F2` (= PIA PACTL via mirror)
won't see the PIA on a U1MB-equipped machine.

### Extended memory banking anomaly

PORTB is shadowed by U1MB.  In **576 KB / 1088 KB modes**, U1MB
modifies BASIC / Game / self-test enables (PORTB bits 1, 6, 7)
**only on changes with the CPU window disabled (bit 4 = 1)**.

This means PORTB writes are **sequence-dependent** — the effective
result depends on the 11-bit state machine the U1MB maintains.

Practical implication: writing PORTB `$FF` then `$FE` may produce
a different state than writing `$00` then `$FE`.

### Cartridge sense anomaly

TRIG3 is emulated for the internal cart.  **It's not sensitive to
trigger latching** (GRACTL bit 2): if either cart is unmapped
while the latch is on, TRIG3 won't reliably stay at 1.

### U1MB register summary

```
$D1BF UPBIBANK   W  (PBI ROM only): D1:D0 bank select
                    (00=$59800, 01=$5B800, 10=$5D800, 11=$5F800)

$D380 UCTL       W  (unlocked only):
                    D7   Lock (write 1, can only unlock via reset)
                    D6   I/O RAM enable
                    D4   SDX disable
                    D3:D2 OS slot select
                    D1:D0 Memory config:
                          00 = 64K
                          01 = 320K Rambo
                          10 = 576K Compy
                          11 = 1088K

$D381 UAUX       W:
                    D7   Flash write enable
                    D6   SoundBoard decoding
                    D5:D4 VBXE address
                    D3:D0 External (no effect on U1MB)

$D382 UPBI/UCAR  W:
                    D7:D6 Game slot
                    D5:D4 BASIC slot
                    D3   PBI button enable
                    D2   PBI emulation enable
                    D1:D0 PBI device ID
                          00 = $01
                          01 = $04
                          10 = $10
                          11 = $40

$D383 COLDF      R/W (until locked): D7 cold-reset flag

$D384 BTNST      R   (always visible):
                    D7   PBI button feature enable
                    D6   External cart RD5 sense

$D5E0 SDXCTL     W   (internal cart only):
                    D7:D6 Cart enable:
                          0x = internal only
                          10 = external only
                          11 = both off
                    D5:D0 Internal cart bank (0-63)
```

## VideoBoard XE (VBXE)

A massive video enhancement: 640× horizontal resolution, 1024
colours, 21-bit colour, 80-column text, blitter, RGB output.
FPGA-based, firmware-upgradable.  Current version: FX 1.26.

### Architecture

VBXE runs **parallel to GTIA**.  It interprets ANTIC's output and
replicates GTIA's behaviour while adding its own extended display
list (XDL) for overlay + attribute layers.

**Reads still come from GTIA itself** — collision registers and
trigger inputs work the same as without VBXE.  VBXE just adds an
*additional* output path.

Timing is driven by ANTIC; VBXE does not trigger VBI or DLI.

### Local memory

512 KB at 14 MHz (8× ANTIC's memory bandwidth).  Used for video
RAM, overlay data, blit buffers, and palette storage.

### MEMAC A (flexible memory access)

Maps 4 / 8 / 16 / 32 KB of VBXE memory into CPU address space at
any 4 KB boundary.

- **Window in CPU space need not align to size** — placement is
  arbitrary on 4 KB boundaries.  Truncated above `$FFFF`; no
  wraparound.
- **Local-memory address MUST align to size** — a 16 KB window
  must point to a 16 KB-aligned region of VBXE local mem.

### MEMAC B (fixed window)

16 KB at `$4000`-`$7FFF`, 16 KB-aligned local pointer.  Lower
priority than MEMAC A if both are configured to the same CPU
address.

### MEMAC overlay behaviour

Behaves like PBI: only overlays system RAM.  Hardware, ROM, or
cart override the overlay.

- **130XE**: ext mem doesn't disable system RAM → MEMAC overlays
  ext mem (you see VBXE memory through the ext-mem window).
- **U1MB**: ext mem disables system RAM → ext mem overlays MEMAC
  (the other way around).

### VBXE RAMBO emulation

Cores type 'r' emulate 320 KB RAMBO via PORTB banking.  Upper
256 KB of VBXE local memory becomes a `$4000`-`$7FFF` window.
**PORTB bits 6 / 5 / 3 / 2 are inverted** → local address bits
17 / 16 / 15 / 14 (all-0 → `$40000`, all-1 → `$7C000`).

### XDL (extended display list)

Enabled by VIDEO_CONTROL bit 0.  Starts at XDL_ADR0-2, begins
immediately after VBI at scan line 8.

Format: 2 control bytes + optional blocks.  A `$FF` byte means
"repeat the previous control 256 additional times".

**Auto-reset each frame**:
- Text scroll = 0
- Overlay width = narrow (%01)
- Priority = `$FF`
- Attribute map disabled (8×8)
- Palettes (0 = ANTIC, 1 = overlay)

**NOT auto-reset**: overlay address, attribute map address.

### Overlay modes

| Mode | Resolution | Bytes/pixel | Colours    |
|------|------------|-------------|------------|
| Standard | 320 px    | 1           | 256        |
| Low res  | 160 px    | 1           | 256        |
| Hi res   | 640 px    | 1 nibble    | 16         |
| Text     | 80 col    | char + attr | 128 fg colours |

### Overlay priority (Table 100)

8-bit mask determining which sources contribute to final pixel
output.  **Bit definitions differ between FX 1.24 and FX 1.26**:

- **FX 1.24**: bit 7 = PF3/P5, bit 6 = PF2.
- **FX 1.26**: bit 7 = background colour, bit 6 = PF2/PF3/P5.

**Priority `$00` displays normally in 1.24 but vanishes in 1.26.**
Software targeting both versions must detect the core revision.

### Collision detection

Different from GTIA:

- **Affected by priority settings 0-5** (GTIA registers all
  collisions regardless of visibility).
- **VBXE flags based on which colour regs contribute to final
  output** (so an obscured player won't flag).
- **P0+P1 collisions flagged only if PRIOR = `$24`** (not `$14`).
- Sensitive to P5 (fifth player) and multi-colour bits.
- **Overlay priority does NOT affect collisions.**

### COLMASK

8 groups of 32 colours in low-res / standard res — 1 bit per
group.  Hi-res filters by byte (left pixel of the pair).

### Text mode

Pairs of (character name, attribute).  Font: 2 KB at 8×8 pixels.
Attribute byte:

```
D6:D0  Foreground colour $00-$7F
D7     Background opacity
```

**Single scan line tall — must be repeated 8× for full character
row.**  Vertical scrolling = offsets within mode lines.

### Attribute map

Per-cell rendering modifier from 8×1 to 32×32 standard-res pixels.
4-byte block:

```
Byte 0  PF0 colour (or hi-res PF3 mask)
Byte 1  PF1 colour
Byte 2  PF2 colour
Byte 3:
  D7:D6  PF palette
  D5:D4  Overlay palette
  D3     Collision enable
  D2     Lo/hi-res reverse
  D1:D0  Overlay priority override (P0-P3 regs)
```

**xcolor** (VIDEO_CONTROL D1): if off, the LSB of colour values
is forced to 0 (NTSC-style colour quantisation).

Maximum 43 cells wide (limited by on-chip buffer); no height
limit.

### Blitter

2-argument source/destination, 2D rectangles, arithmetic and
logical operations.  **14 MHz local bus only** — cannot blit to
main memory.  Each blit entry is 21 bytes.  Blit list is
contiguous (no JMP support).  IRQ on blit completion.

### Blit modes (Table 103)

```
0  Copy
1  Byte stencil (transparent zero)
2  Add
3  OR
4  AND
5  XOR
6  Nibble stencil (hires sprite)
```

### Blitter speed (Table 104)

```
1 cyc / byte:   $00 source (fill optimization)
2 cyc / byte:   mode 0 (copy) or mode 4 (AND)
3 cyc / byte:   mode 1/2/3/5/6 with non-$00 source
```

**X-zoom of $00 source**: 1 cycle.  **Y-zoom does NOT optimize**:
a 2×8 zoom is faster done as transposed 8×2.  **No AND/OR
optimization for $FF**.

### DMA priority

8-cycle sequence per scanline:

```
Cycle  Source
0      MEMAC A (if active, odd cycles)
1      Overlay (if active, even cycles — no MEMAC collision)
2      MEMAC A
3      Overlay
4      XDL / attribute map
5      XDL / attribute map
6-7    Blitter (lowest priority)
```

Blitter gets 236-912 cycles per scanline depending on what else
is consuming DMA.  Attribute map: 172 bytes per HBLANK per cell
row (≤26 machine cycles).

### Soft reset gotcha

**Any write to `$D080`-`$D0FF` (GTIA address space)** triggers
a VBXE soft reset.  This is a feature — software can reset VBXE
without explicit knowledge of which port it's on — but **writing
$D080 every frame causes a blank display** because the reset is
fired before the frame can paint.

### Register map ($D640-$D65F or $D740-$D75F)

```
$Dx40 CORE_REVISION   R / VIDEO_CONTROL W
        VIDEO_CONTROL: D3:D2 transparency, D1 xcolor, D0 XDL en
$Dx41 MINOR_REVISION  R / XDL_ADR0 W
$Dx42-43              XDL_ADR1/2 W
$Dx44 CSEL            W  (colour select for palette write)
$Dx45 PSEL            W  (palette select)
$Dx46-48 CR/CG/CB     W  (palette R/G/B — auto-increments CSEL
                          when $Dx48 is written)
$Dx49 COLMASK         W
$Dx4A COLDETECT/COLCLR R/W
$Dx50-52 BL_ADR0-2    W  (blit list address)
$Dx53 BLITTER_BUSY    R / BLITTER_START W
$Dx54 IRQ_STATUS      R / IRQ_CONTROL W
        IRQ_CONTROL D0: blitter complete IRQ enable
$Dx55-58 P0-P3        W  (overlay priority registers)
$Dx5D MEMAC_B_CONTROL W
$Dx5E MEMAC_CONTROL   R/W
$Dx5F MEMAC_BANK_SEL  R/W
```

## APE Warp+ OS 32-in-1

AtariMax internal OS replacement.

- 4 Mbit (512 KB) flash with **32 × 16 KB OS slots**, bank-switched.
- A0-A13 + data wired via OS socket; **NOT R/W or A14-A15**
  → maps only within OS + self-test regions, can't flash from
  computer.
- 3 external connections: select button, PIA PB7, reset signal
  (bidirectional).

### Slot layout

Each 16 KB OS slot:

```
First 4 KB    →  $C000-$CFFF (OS lower half)
Next 2 KB     →  $5000-$57FF (self-test window)
Last 10 KB    →  $D800-$FFFF (OS upper half)
```

**Slot $1F = menu** (mapped as OS, **not** pre-OS BIOS like
U1MB).

### PB7 communication protocol

Low-speed asynchronous serial, bidirectional, ~1,100 baud,
3-byte packets with a signature byte.

- Query current slot: `$55 20 20` → response `$AA YY YY` (where
  YY = current NVRAM slot number).
- Select slot: `$55 XX XX` → write NVRAM, remap, reset.

### Select + Reset

Holding the Select button while pressing Reset **forces the menu
(slot $1F)** without changing NVRAM.  The select state is sensed
in hardware — software can't block it.

Option key is software-only (Option + Select + Reset enables
APE remote control).

## Bit-3 Full-View 80

An Atari 800-only add-on that replaces RAM slot 3.  Provides
80-column text via a separate CRTC chip.

### Hardware

- Synertek 6545-1 CRTC.
- 2 KB video RAM.
- 4 KB character EPROM.
- 4 KB firmware EPROM (16 banks of 256 B at `$D600`-`$D6FF`).

### Registers

```
$D580 W  CRTC register address
       R  CRTC status
$D581 R/W CRTC register data
```

### Display

- 80 cols × 26 rows of 8×10 cells + 4 extra scan lines.
- 2× Fsc dot clock (14.31 MHz).
- 15.839 KHz H sync, 59.995 Hz V sync.
- Pixel aspect ratio 6/14 = 0.429.

### VRAM access (Synertek transparent memory)

The 6545-1 auto-generates VRAM update cycles during blanking.
Procedure:

1. Write the dummy register `$1F` (via `$D580`).  This clears
   the ready bit and schedules an update at the next blanking
   window.
2. Latch the byte to write into `$D583`.
3. Write `$D585` to trigger the VRAM write.
4. The update address auto-increments after each write.

**VRAM `$0000`-`$07FF` is mirrored at `$0800`-`$0FFF`** for
wraparound scroll convenience.

### Character generator

4 KB EPROM organised as 8×16 character cells (but firmware only
uses the first 10 rows).  **Pixels are stored LSB-to-MSB
(reversed from ANTIC)** — the leftmost pixel is bit 0.  Bit 7
selects inverse externally; the EPROM stores 256 uninverted
chars only.

### Video switch

When the Full-View 80 is not active, video passes through from
ANTIC + GTIA.  Switching via `$D508` bit 4.

### Control register $D508

Write-only.  Bits:

```
D5    Firmware bank bit 3
D4    Video switch (1 = 80-col mode)
D3    Video blank (1 = blank)
D2    Firmware bank bit 2
D1    Firmware bank bit 1
D0    Firmware bank bit 0
```

Reset on power-up is `$00`.

## See also

- [system-architecture.md](system-architecture.md) — MMU details.
- [cartridges.md](cartridges.md) — SDX banking similar to SIDE.
- [pbi.md](pbi.md) — Ultimate1MB's PBI emulation feature.
