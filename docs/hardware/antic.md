# ANTIC

ANTIC is the Atari's programmable DMA controller for display
generation.  It reads a display list (a small program in memory)
that tells it which graphics modes to display on which scanlines,
fetches the corresponding character or bitmap data, and feeds the
resulting pixel stream to GTIA over a 3-bit bus.

ANTIC also drives player-missile graphics DMA, generates DLIs, and
fires the VBI.  Reading and understanding the display list is
usually the first step in reverse-engineering any title's graphics.

## Registers ($D400-$D40F)

| Addr  | R | W      | Notes |
|-------|---|--------|-------|
| $D400 |   | DMACTL | DMA control — see below |
| $D401 |   | CHACTL | Character control (mode 2/3 only) |
| $D402 |   | DLISTL | Display list low byte |
| $D403 |   | DLISTH | Display list high byte (10-bit counter) |
| $D404 |   | HSCROL | Horizontal scroll, 0-15 colour clocks |
| $D405 |   | VSCROL | Vertical scroll, 0-15 scan lines |
| $D407 |   | PMBASE | P/M memory base |
| $D409 |   | CHBASE | Character set base |
| $D40A |   | WSYNC  | Halts CPU until HBLANK |
| $D40B | VCOUNT |   | Vertical line counter ÷ 2 |
| $D40C | PENH |     | Light pen H latch |
| $D40D | PENV |     | Light pen V latch |
| $D40E |   | NMIEN  | NMI enable (DLI / VBI / reset) |
| $D40F | NMIST | NMIRES | NMI status (read) / clear (write) |

### DMACTL bits

```
D7  unused
D6  unused
D5  Display list DMA enable
D4  P/M vertical resolution (0 = 2-line, 1 = 1-line)
D3  Player DMA enable
D2  Missile DMA enable (auto-enabled when D3=1 — GTIA timing)
D1  Playfield width bit 1
D0  Playfield width bit 0
```

Playfield widths:

```
D1 D0  Width        Visible colour clocks   Chars in mode 2
 0  0  Off          (no playfield)          —
 0  1  Narrow       128                     32
 1  0  Normal       160                     40
 1  1  Wide         192 (~176 visible)      48 (~44 visible)
```

### CHACTL bits

```
D2  Vertical reflect    (chars with name bit 7 = 1)
D1  Invert              (chars with name bit 7 = 1)
D0  Blank               (chars with name bit 7 = 1)
```

CHACTL only affects modes 2 and 3.  The "blank" bit, despite its
name, doesn't blink anything — it only hides characters that have
their high-bit name byte set.  To get actual blinking, toggle bit 0
in a VBI handler.

### PMBASE and CHBASE

Both encode an address as the high byte of a page-aligned base.

```
PMBASE  D7:D2 → A15:A10 in 2-line P/M mode (1KB align)
        D7:D3 → A15:A11 in 1-line P/M mode (2KB align)

CHBASE  D7:D2 → A15:A10 for modes 2-5 (1KB align, 128 chars)
        D7:D1 → A15:A9  for modes 6-7 (512B align, 64 chars)
```

Setting PMBASE = `$08` puts P/M data at `$0800` (2-line mode) or
`$0800` aligned to 2KB (1-line mode).  CHBASE = `$E0` points at the
Atari OS ROM character set at `$E000`.

### WSYNC

Writing any value to `$D40A` halts the CPU until ANTIC reaches
cycle 105 of the next scanline (typically — DMA contention can
push it to 107).  This is the canonical "wait for HSYNC" idiom,
used in DLI handlers to spread effects across multiple scanlines.

**Gotcha**: WSYNC has up to a 3-cycle variance in release timing
depending on whether the next cycle is contested by ANTIC DMA.
Don't write `sta wsync` immediately followed by another `sta wsync`
without other work in between — the second one may release at an
unexpected position.

### VCOUNT

Read returns the vertical line counter divided by 2.  So:

- NTSC: 0 to 130 (262 scanlines, 131 read values; line 261 reads
  as 130).
- PAL: 0 to 155 (312 scanlines, 156 read values).

VCOUNT increments at cycle 110 of each scanline.  Note that
**ANTIC counts scan-line pairs**, so to wait for "scan line 200"
you compare VCOUNT against 100 (= 200 / 2).

Visible playfield: lines 8-247 NTSC, 8-247 PAL.  VBLANK starts at
line 248 on NTSC, line 248 on PAL too (PAL just has more total
lines).

### PENH / PENV

Light-pen / light-gun horizontal and vertical position latches.
**These are NOT cleared on reset** — they retain the last value
since the machine was powered.  `PENV` can read as `$FF` until
the first trigger event.  Code that uses light pens should
explicitly initialise these or check that a trigger has fired
before reading.

The horizontal latch is delayed by 30-60 colour clocks from the
actual GTIA beam position due to internal pipeline delays.

### NMIEN and NMIST

```
NMIEN bits (write to enable):
  D7  DLI enable
  D6  VBI enable
  D5  RNMI enable (system reset NMI, 400/800 only)

NMIST bits (read for pending source):
  D7  DLI pending
  D6  VBI pending
  D5  RNMI pending
  D4..D0  always 1
```

The OS's NMI dispatcher reads NMIST, branches based on the highest
priority bit set (DLI > VBI > RNMI), jumps through the appropriate
shadow vector, then writes any value to NMIRES (`$D40F`) to clear
all NMIST bits before RTI.

**Auto-clear quirk**: a DLI's NMIST bit 7 is *automatically*
cleared when the VBI bit (NMIST bit 6) becomes set at scanline 248.
This means a missed DLI doesn't pile up — it just gets dropped at
the start of VBLANK.

## Display list

The display list is a small program ANTIC executes once per frame.
Each instruction is **one byte**, optionally followed by a 2-byte
operand for LMS or JMP/JVB.

### Instruction format

```
D7  HS    Horizontal scroll enable for this row
D6  VS    Vertical scroll enable
D5  LMS   Load Memory Scan (next 2 bytes are the new fetch address)
D4  DLI   Fire DLI at end of this mode line
D3-D0     Mode select (see table below)
```

### Modes

| Mode | Type      | Resolution                | Cols | Rows | Colour |
|------|-----------|---------------------------|------|------|--------|
| 0    | Blank     | (bits 4-6 = 1..8 lines)   | —    | —    | BAK    |
| 1    | Jump      | JMP (bit 6=0) / JVB (1)   | —    | —    | —      |
| 2    | Char text | 40×24                     | 40   | 8    | hires  |
| 3    | Char text | 40×19, lowercase descend  | 40   | 10   | hires  |
| 4    | Char 4-c  | 40×24                     | 40   | 8    | 4-col  |
| 5    | Char 4-c  | 40×12 (double height)     | 40   | 16   | 4-col  |
| 6    | Char 5-c  | 20×24 (wide chars)        | 20   | 8    | 5-col  |
| 7    | Char 5-c  | 20×12 (double height)     | 20   | 16   | 5-col  |
| 8    | Bitmap    | 40×24                     | 40   | 8    | 4-col  |
| 9    | Bitmap    | 80×48                     | 80   | 4    | 2-col  |
| A    | Bitmap    | 80×48                     | 80   | 4    | 4-col  |
| B    | Bitmap    | 80×96                     | 80   | 2    | 2-col  |
| C    | Bitmap    | 80×192                    | 80   | 1    | 2-col  |
| D    | Bitmap    | 160×96                    | 160  | 2    | 4-col  |
| E    | Bitmap    | 160×192                   | 160  | 1    | 4-col  |
| F    | Bitmap    | 320×192                   | 320  | 1    | hires  |

"hires" modes (2, 3, F) are monochrome: PF2 supplies the background
colour, PF1's *luminance* (not hue) is XOR'd into the pixel.

### Mode 0 — blank lines

Mode 0 with bits 4-6 controlling the count:

```
$00  1 blank line
$10  2 blank lines
$20  3 blank lines
$30  4 blank lines
$40  5 blank lines
$50  6 blank lines
$60  7 blank lines
$70  8 blank lines
```

Add `$80` to set the DLI bit on the last blank line.  Add `$40` for
VS (vertical scroll on blank lines is rare).

### Mode 1 — Jump

Two flavours:

```
$01  JMP — next 2 bytes = new DLISTL/H.  ANTIC continues immediately.
$41  JVB — next 2 bytes = new DLISTL/H.  ANTIC stops until VBLANK.
```

A display list **must** end with JVB to repeat next frame.  The
JMP variant is rare; it's mostly used to "jump over" a hole in the
display list because of a 1KB alignment boundary (see below).

### LMS — Load Memory Scan

Setting bit 5 of any mode byte makes ANTIC consume the next 2 bytes
as a new memory address.  ANTIC fetches data from there for the
current mode line and continues from that address for subsequent
mode lines until another LMS appears.

This is how scrolling and split-screen are typically done: a row of
mode-E with LMS to `$3000` displays one image, then a row of mode-E
with LMS to `$4000` displays a completely different image — useful
for status bars that should not scroll while the playfield does.

### DLI — Display List Interrupt

Setting bit 7 of any mode byte (except a JMP/JVB) causes ANTIC to
fire NMI at the **end** of the last scanline of that mode row.  The
OS dispatches via VDSLST (`$0200/01`).

The DLI handler typically:

1. PHA / TXA / PHA / TYA / PHA (save registers).
2. CLD (defuse decimal mode — see [cpu-6502.md](cpu-6502.md)).
3. Wait for HSYNC via WSYNC if a clean cut between rows is wanted.
4. Write colour / position / etc. registers for the next mode line.
5. Restore registers and RTI (often jumping through OS exit at
   `$E462` which handles the pull sequence + RTI).

### DLISTH 10-bit counter

DLIST is a 10-bit counter — DLISTL is the full 8 bits but DLISTH
contributes only the *upper* 2 bits.  The practical consequence:
**the display list cannot cross a 1KB boundary** without a JMP.
ANTIC will wrap the low 10 bits within the current 1KB page and
silently fetch garbage.

If you put a display list at `$3F00` and it grows beyond `$3FFF`,
you need an explicit JMP somewhere to relocate to a fresh 1KB page.
River Raid sneaks under this — its display list is `$3F00`-`$3FB7`,
well within one page.

## Scrolling

### Horizontal — HSCROL ($D404)

4 bits, colour-clock precision.  Range 0-15.  Affects mode lines
that have the HS bit set in their DL instruction.

Mechanism: ANTIC fetches one extra unit per HSCROL step.  At
HSCROL=0 the data starts at the LMS address; at HSCROL=15 it
starts 15 colour clocks later, with the first 15 cclks of the next
fetch unit appearing on the left edge.

**Quirk**: odd values of HSCROL have the **same fetch pattern** as
the next-lower even value, just with one extra cycle of pipeline
delay.  This means odd HSCROL values in GTIA modes 9/10/11 (which
care about pixel boundaries) shift the colour boundaries by 1
colour clock and produce slightly different pixels than the
even values.

### Vertical — VSCROL ($D405)

4 bits, scan-line precision.  Range 0-15.  Affects mode lines
that have the VS bit set in their DL instruction.

- On the **first** VS-enabled line of a scrolled region, VSCROL is
  the index of the first row of the mode line to display
  (shortens the line by skipping top rows).
- On the **last** VS-enabled line, VSCROL is the index of the
  last row to display (lengthens the line by including extra
  rows at the bottom).

**Timing constraint**: VSCROL must be written by cycle 0 of the
line that starts the scrolling region.  If you write it later in
that scanline, ANTIC will use the previous value for the current
line and your write for the *next*.

### The GTIA 9++ trick

Changing VSCROL late in a scan line causes ANTIC to re-fetch from
a different row of the current mode line — producing "extra"
pixels that don't exist in normal output.  Used for clever
overlapping effects in some demos.

## Display list interrupt scheduling

Multiple DLIs in one frame: just set bit 7 on every mode byte that
should fire one.  Common pattern: a frame with 24 DLIs, one per
character row, each rewriting COLPF0 for a rainbow effect.

The handler at VDSLST is *shared* among all DLIs.  It typically
maintains a state index in zero-page that's reset by the VBI:

```
vbi_handler:
    lda #$00
    sta dli_state          ; reset to first split
    rti

dli_handler:
    cld
    pha
    ldx dli_state
    lda colour_table,x
    sta wsync
    sta colpf0
    inc dli_state
    pla
    rti
```

## P/M DMA

When DMACTL bits 2 and/or 3 are set, ANTIC fetches player-missile
graphics data from RAM each scanline and feeds it to GTIA's GRAFPn
registers automatically.

### 2-line resolution (DMACTL bit 4 = 0)

```
PMBASE-aligned to 1KB.  Layout from PMBASE:
  +$000  missile shapes (1 byte/row, 4 missiles packed)
  +$200  P0 graphics    (1 byte per 2 scanlines)
  +$280  P1 graphics
  +$300  P2 graphics
  +$380  P3 graphics
```

Each player gets 128 bytes; each byte covers 2 scanlines (the
"2-line resolution" — vertical pixels are 2 scanlines tall).

### 1-line resolution (DMACTL bit 4 = 1)

```
PMBASE-aligned to 2KB.  Layout from PMBASE:
  +$300  missile shapes
  +$400  P0 graphics
  +$500  P1 graphics
  +$600  P2 graphics
  +$700  P3 graphics
```

Each player gets 256 bytes; each byte covers 1 scanline.  Sharper
sprites at the cost of more memory.

### DMA timing

P/M fetches happen near the end of each scanline:

```
Cycle 104  Missiles (1 byte for all 4)
Cycle 105  P0
Cycle 106  P1
Cycle 107  P2
Cycle 108  P3
```

This is **after** WSYNC release (cycle 105), which is why DLI
handlers can do `sta wsync` and *then* write HPOSPn for the new
scanline — the missile/player fetches are already done by then.

### Manual P/M graphics

If DMA is disabled, GTIA's GRAFPn / GRAFM registers are not
overwritten by ANTIC.  Code can write them directly per scanline
in the DLI handler.  This is rarely worth it (CPU cycles are
precious in DLI), but possible.

## VBI dispatch

ANTIC sets NMIST bit 6 at scan line 248 (start of VBLANK).  The OS
NMI dispatcher branches to VVBLKI (`$0222/23`) for the immediate
VBI, runs through OS Stage 1 (RTCLOCK increment, ATTRACT counter,
key repeat, SIO timer ticks), then branches to VVBLKD (`$0224/25`)
for the deferred VBI.  Carts that need more cycles per frame than
fit in stage 2 install their own handler at VVBLKI to preempt the
OS chain entirely.

### Stage 1 work (immediate)

The OS executes this before calling the user's VVBLKD vector:

1. Increment RTCLOCK at `$0012`/`$0013`/`$0014` (24-bit jiffy
   counter).
2. Tick the ATTRACT counter.  If non-zero for too long, ATTRACT
   mode kicks in (colour cycling to prevent CRT burn-in).
3. Update key-repeat state.
4. Tick down CDTMV1-5 timers; if any reaches 0, JSR through
   CDTMA1/2 or set CDTMF3/4/5 flags.
5. Update controller shadows (STICK0-3, STRIG0-3) from PORTA/B
   and TRIGn.

Total stage-1 budget: ~50-100 cycles depending on what fires.

### Stage 2 work (deferred)

OS Stage 2 (VVBLKD) does the more expensive bookkeeping:

1. Update PADDLn (POT shadows) — runs POTGO and reads back.
2. Service SIO timeouts.
3. Reload colour shadows (COLOR0-COLOR4 → COLPF0-3, COLBK).
4. Various other shadow → register copies.

A cart that wants exclusive control of frame timing installs at
VVBLKI and *doesn't* JMP to the OS's stage 2 — it does its own
work and goes straight to the NMI exit at `$E462`.

## Common DMA quirks

### Abnormal DMA propagation

Changing DMACTL mid-screen leaves ANTIC's fetch state in an
intermediate position.  The result: subsequent rows display
garbled data from a misaligned fetch.  Safe practice: only change
DMACTL during VBLANK, or in a DLI on a row that explicitly
restarts via LMS.

### Hi-res scan-line 247 bug

In hi-res modes (2, 3, F), the last scanline of the last mode row
sometimes misrenders due to ANTIC reaching the fetch boundary at an
unfortunate time.  Workaround: end the playfield 1 scanline early,
or accept the cosmetic glitch.

### Wide playfield virtual DMA

In wide playfield mode (DMACTL bits 1-0 = 11), ANTIC fetches more
data than is actually displayed (the rightmost ~16 cclks fall off
the visible screen).  These off-screen fetches can still trigger
collisions (GTIA sees the players against the playfield even though
the playfield is invisible).  Carts use this for "off-screen
collision avoidance" — moving players just outside the visible
area to clear their collision state.

### Cycle stealing

Heavy modes leave very few CPU cycles per scanline:

```
Mode 2 + P/M DMA + HSCROL:        ~8 cycles
Mode 2 (narrow) no scroll:        ~50 cycles
Mode E + P/M:                     ~20 cycles
Mode 8 (low DMA):                 ~80 cycles
```

DLI handlers must fit in whatever's left.  See [cpu-6502.md](cpu-6502.md)
for the cycle-budget analysis.

## NMI source priority

When multiple NMIs are pending simultaneously (rare, but possible):

```
DLI  >  VBI  >  RNMI
```

The OS handler reads NMIST and dispatches the highest-priority
pending source.  Other sources remain set in NMIST and fire on
the next NMI cycle (a few CPU cycles later).

## See also

- [gtia.md](gtia.md) — what ANTIC feeds to.
- [register-map.md](register-map.md) — full bit layouts.
- [cpu-6502.md](cpu-6502.md) — cycle budget, interrupt entry timing.
