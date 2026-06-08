# GTIA / CTIA

GTIA (and its predecessor CTIA) is the video output chip.  It takes
a 3-bit pixel stream from ANTIC, mixes in player-missile sprites,
applies colour and priority, and produces the composite TV signal.
It also reads the 4 joystick triggers and the 3 console keys
(START / SELECT / OPTION).

CTIA (early 400/800) supports only the standard ANTIC modes 2-F.
GTIA (most 800 / all XL/XE) adds three "special" modes — 9, 10, and
11 — that produce 16 luminance, 9 colour, and 16 hue images
respectively.  FGTIA is the PAL-only variant with adjusted
colour-burst timing.

## Colour encoding

Atari colour is packed in a single byte:

```
%HHHH LLLO
 hue  luma 0(ignored)
```

- 4-bit hue (0-15).  Hue 0 produces no colour signal — pure
  greyscale.
- 3-bit luma (0-7).  The low bit is normally always 0 (so colour
  values are even); GTIA mode 9 unlocks the low bit for 16 distinct
  luminance steps.
- LSB ignored on writes.

Total palette: 16 hues × 8 luma = 128 visible colours, expandable
to 256 in GTIA mode 9 by setting bit 0.

## Registers ($D000-$D01F)

GTIA has two distinct register sets at the same addresses: **read
gives one thing, write gives another**.  This is the most common
source of confusion when reading disassembly.  Some addresses are
the same R and W meaning (CONSOL, mostly), most are not.

### Write registers (computer → GTIA)

| Addr   | Name   | Purpose |
|--------|--------|---------|
| $D000  | HPOSP0 | Player 0 horizontal position |
| $D001  | HPOSP1 | Player 1 horizontal position |
| $D002  | HPOSP2 | Player 2 horizontal position |
| $D003  | HPOSP3 | Player 3 horizontal position |
| $D004  | HPOSM0 | Missile 0 horizontal position |
| $D005  | HPOSM1 | Missile 1 horizontal position |
| $D006  | HPOSM2 | Missile 2 horizontal position |
| $D007  | HPOSM3 | Missile 3 horizontal position |
| $D008  | SIZEP0 | Player 0 size (00=1×, 01=2×, 10=1×, 11=4×) |
| $D009  | SIZEP1 | Player 1 size |
| $D00A  | SIZEP2 | Player 2 size |
| $D00B  | SIZEP3 | Player 3 size |
| $D00C  | SIZEM  | All 4 missile sizes packed (2 bits each: M3 M2 M1 M0) |
| $D00D  | GRAFP0 | Player 0 graphics (8 bits, MSB-first) |
| $D00E  | GRAFP1 | Player 1 graphics |
| $D00F  | GRAFP2 | Player 2 graphics |
| $D010  | GRAFP3 | Player 3 graphics |
| $D011  | GRAFM  | Missile graphics (2 bits each: M3 M2 M1 M0) |
| $D012  | COLPM0 | Player/missile 0 colour |
| $D013  | COLPM1 | Player/missile 1 colour |
| $D014  | COLPM2 | Player/missile 2 colour |
| $D015  | COLPM3 | Player/missile 3 colour |
| $D016  | COLPF0 | Playfield colour 0 |
| $D017  | COLPF1 | Playfield colour 1 |
| $D018  | COLPF2 | Playfield colour 2 |
| $D019  | COLPF3 | Playfield colour 3 |
| $D01A  | COLBK  | Background colour (HBLANK / VBLANK) |
| $D01B  | PRIOR  | Priority + GTIA mode select |
| $D01C  | VDELAY | Per-sprite vertical delay |
| $D01D  | GRACTL | GRA control (DMA enables, trigger latch) |
| $D01E  | HITCLR | Strobe — write any value to clear collisions |
| $D01F  | CONSOL | Console-key output (and speaker) |

### Read registers (GTIA → computer)

| Addr  | Name  | Meaning |
|-------|-------|---------|
| $D000 | M0PF  | Missile 0 ↔ playfield collision (1 bit per PF) |
| $D001 | M1PF  | Missile 1 ↔ playfield |
| $D002 | M2PF  | Missile 2 ↔ playfield |
| $D003 | M3PF  | Missile 3 ↔ playfield |
| $D004 | P0PF  | Player  0 ↔ playfield |
| $D005 | P1PF  | Player  1 ↔ playfield |
| $D006 | P2PF  | Player  2 ↔ playfield |
| $D007 | P3PF  | Player  3 ↔ playfield |
| $D008 | M0PL  | Missile 0 ↔ player (1 bit per player) |
| $D009 | M1PL  | Missile 1 ↔ player |
| $D00A | M2PL  | Missile 2 ↔ player |
| $D00B | M3PL  | Missile 3 ↔ player |
| $D00C | P0PL  | Player  0 ↔ player |
| $D00D | P1PL  | Player  1 ↔ player |
| $D00E | P2PL  | Player  2 ↔ player |
| $D00F | P3PL  | Player  3 ↔ player |
| $D010 | TRIG0 | Joystick 0 trigger (1=released, 0=pressed) |
| $D011 | TRIG1 | Joystick 1 trigger |
| $D012 | TRIG2 | XL/XE: always 1. XEGS: keyboard sense bit |
| $D013 | TRIG3 | XL/XE: 1 if cart maps $A000-$BFFF, 0 if not |
| $D014 | PAL   | %0001=PAL, %1111=NTSC. Only bits 1-3 reliable |
| $D01F | CONSOL | Console-key state (read while bit 3 driven) |

The "P0 never collides with itself" rule means the corresponding
bit in P0PL is always 0 (and the diagonal of the missile-vs-player
matrix has no entry, since there are no missile-vs-missile
collisions).

## Horizontal position units

HPOSPn / HPOSMn values are **colour clocks** (≡ 2 hi-res pixels =
1 lo-res pixel).  Scanline runs 0-227 colour clocks; visible
playfield depends on width:

```
PF Width   Visible HPOS range
Narrow     $40-$BF  (128 cclks)
Normal     $30-$CF  (160 cclks)
Wide       $22-$DD  (192 cclks)
```

`$80` is the centre of every width.  Values outside the visible
range place the sprite off-screen — sprites stay positioned but
aren't drawn, and (importantly for collision games) **collisions
still register** if a sprite overlaps a player or playfield in the
off-screen DMA region (see "wide playfield virtual DMA" in
[antic.md](antic.md)).

## Player-missile graphics

GTIA supports four players (each an 8-pixel-wide column with
arbitrary bitmap content) and four missiles (each 2 pixels wide).

### Sizes

```
SIZEPn bits:    00 = normal (1×)
                01 = double (2×)
                10 = normal (1×, same as 00)
                11 = quadruple (4×)

SIZEM bits (2 per missile, packed M3:M2:M1:M0):
                00 = normal
                01 = 2×
                10 = normal
                11 = 4×
```

**Size code %10 is the same as %00 numerically but produces a
shift-register anomaly**: when you switch *from* size 10 *to*
another size, the GTIA shift register can lock up and output the
same bit repeatedly.  Most code uses %00 / %01 / %11.  Some titles
exploit %10's anomaly for unusual effects.

### Graphics input

Two paths feed GRAFPn / GRAFM:

1. **ANTIC DMA** (if DMACTL bits 2/3 set and GRACTL bits 0/1
   set): ANTIC reads from PMBASE + offset every 1 or 2 scanlines
   and writes to GRAFPn / GRAFM automatically.
2. **CPU writes** to GRAFPn / GRAFM directly: software P/M
   graphics.  Rare on Atari because DMA is so capable, but used
   for very specific effects (mid-scanline shape changes).

To use DMA, set:

- `DMACTL` bits 4 (resolution), 3 (players), 2 (missiles) as
  appropriate.
- `GRACTL` bits 0 (missile output enable), 1 (player output
  enable).
- `PMBASE` to the page-aligned base address.

### VDELAY

`VDELAY` (`$D01C`) provides 8 bits, one per sprite:

```
Bit 7 = P3 delay
Bit 6 = P2 delay
Bit 5 = P1 delay
Bit 4 = P0 delay
Bit 3 = M3 delay
Bit 2 = M2 delay
Bit 1 = M1 delay
Bit 0 = M0 delay
```

In **2-line P/M resolution**, setting a sprite's VDELAY bit makes
GTIA load that sprite's data on odd scanlines only — effectively
shifting it down 1 scanline.  Pairs of sprites can have one
delayed and one not to produce sub-pair effects.

**VDELAY has no effect on 1-line P/M resolution** (it would
literally halve the vertical resolution) and **no effect on
CPU-driven GRAFPn writes** (it only gates ANTIC's DMA path).

## Priority

`PRIOR` (`$D01B`) is one of the trickier registers.  Two functions
share the same byte: priority mode in bits 3:0, multi-features in
bits 4:5, GTIA special mode in bits 7:6.

### Bits 3:0 — priority mode (one-hot)

Set exactly one of these:

```
%0000  Special mix:  P0/P1 ORed with PF0/PF1, P2/P3 ORed with PF2/PF3
%0001  P0..3  > PF0..3   > BAK   (sprites in front)
%0010  P0/P1  > PF0..3   > P2/P3 > BAK
%0100  PF0..3 > P0..3    > BAK   (playfield in front)
%1000  PF0/PF1 > P0..3   > PF2/PF3 > BAK
```

**Multiple bits set produce BLACK** in many combinations — the
priority logic is one-hot only.  This is sometimes used
intentionally for cheap black fills.

### Bits 4:5 — multi-features

```
Bit 4  Fifth player:        when set, missiles all share the COLPF3
                            colour and act as a "fifth player"
                            independent of their player.  Position
                            and graphics still come from missile
                            registers.
Bit 5  Multi-colour player: when set, P0 and P1 OR their colours
                            (similarly P2/P3, M0/M1, M2/M3).  Used
                            to produce more than 2 colours per
                            player.
```

### Bits 7:6 — GTIA mode (PRIOR[7:6])

The GTIA special modes only work when **ANTIC is in mode 2, 3, or
F** (the hires bitmap modes).  They reinterpret the 1-bit/pixel
data ANTIC sends.

```
%00  Normal — modes 2/3/F act as standard
%01  GTIA mode 9 — 16 luminance values per pixel, 2-cclk pixels,
                    COLBK provides hue.  Full 256-colour palette
                    via the LSB-of-luma trick.
%10  GTIA mode 10 — 9-colour LUT mode.  4-bit pixel:
                    0000-0011 → COLPM0-COLPM3
                    0100-0111 → COLPF0-COLPF3
                    1xxx       → COLBK
                    **Shifted 1 cclk right** vs. other modes.
                    Players have priority over playfield codes.
%11  GTIA mode 11 — 16 hues per pixel, COLBK provides luma.
```

GTIA mode transitions (writes to PRIOR[7:6]) take effect 1-4 cclks
later depending on direction.  See "mid-screen GTIA write delays"
below.

## Collisions

GTIA tracks 60 bits of collision state:

- **32 player/missile vs. playfield**: P0-P3 and M0-M3 each have a
  4-bit register where each bit corresponds to playfield colour 0-3.
- **16 missile vs. player**: M0-M3 each have a 4-bit register where
  each bit corresponds to P0-P3.
- **12 player vs. player**: P0-P3 each have a 4-bit register but a
  player never collides with itself, so the corresponding bit is
  always 0.  This means 16 bits total but only 12 distinct pairs
  (since P0PL bit 1 = P1PL bit 0 = "P0 ↔ P1 collision" → 6 unique
  pairs).
- **NO missile-vs-missile collisions** — the hardware doesn't track
  them.

Collisions are **reported at display time** — the CPU must read
the registers *after* the display has reached the position where
the collision would happen.  Reading mid-frame samples the partial
state to date.

Collision behaviour subtleties:

- **Hi-res modes**: every set bit in mode-2/3/F registers as PF2
  for collision purposes (the chroma overlay PF1 doesn't generate
  separate collisions).
- **GTIA mode 9 and 11**: no playfield collisions (the modes
  don't have distinct PF "colours" to collide with).
- **GTIA mode 10**: collisions register only for codes that
  resolve to COLPF0-3.
- **Same colour can collide** — there's no colour-discrimination
  in the collision detector; if a player's pixel overlaps a
  playfield pixel at the same hardware position, the bit sets
  regardless of whether they're the same colour visually.

### HITCLR

Write any value to `$D01E` to clear **all** collision registers in
one operation.  Typical pattern: read collisions in VBI, HITCLR
just before re-enabling display for the next frame.

## CONSOL ($D01F)

Bit 3 is the console speaker.  Writing 0 drives the speaker (clicks
on transition); writing 1 silences it.  The OS uses this for the
keyboard click.

Bits 0-2 are the console keys: **START** (D0), **SELECT** (D1),
**OPTION** (D2).  They're active-low — read as 0 when pressed.

CONSOL is bidirectional: writing pulls a bit low (output mode),
reading samples the current state.  To read the keys reliably,
write `$08` first (drives D3 high, leaves D0-2 in input mode):

```
lda #$08
sta consol
lda consol
and #$07     ; D0-2 = START/SELECT/OPTION, 0=pressed
```

**5200 difference**: CONSOL on the 5200 is **output-only** — used
to multiplex which controller is being read (bits 0-1) and to
gate analog stick power (bit 2).  No console keys exist on 5200.
See [5200.md](5200.md).

## TRIG0-TRIG3

The four joystick triggers, one bit each.  0 = pressed,
1 = released.

- **TRIG0, TRIG1**: joystick port 1 and 2 triggers (all models).
- **TRIG2**: XL/XE always reads 1.  XEGS: low when keyboard
  module is detached.
- **TRIG3**: XL/XE: cartridge detection (1 if `$A000`-`$BFFF` is
  mapped to a cart).  Used by the OS to decide whether to boot
  cart or disk.

`GRACTL` bit 2 controls **trigger latching**: when set, triggers
that go to 0 stay at 0 until the bit is cleared and re-asserted.
Without latching, triggers reflect the current button state.

## Mid-screen write delays

Writing to GTIA mid-scanline has variable effective-cycle delays:

```
Register          Effect appears at cycle (after write at cycle 65):
Color reg         +1 cclk
PRIOR bits 0-3,5  +2 cclks
PRIOR bit 4       +2 to +3 cclks (temperature sensitive!)
PRIOR bits 6-7    +3 to +5 cclks (transition artifacts)
GRAFPn            +3 cclks (only when sprite re-triggers)
HPOSPn / SIZEPn   +5 cclks
```

The PRIOR bit 4 (fifth player) timing variance is the famous
"temperature-sensitive fifth-player flicker" — some demos test
for ambient temperature by counting the delay.

GTIA mode transitions (PRIOR[7:6] changes) have characteristic
artifacts:

- **8 → 9 or 11**: clean at +4 cclks.
- **8 → 10**: clean at +3 cclks.
- **9/11 → 8**: 1-2 cclk transition zone.  "Pseudo mode E" appears
  briefly — ANTIC's mode F output is reinterpreted by GTIA as a
  low-resolution 4-colour stream.
- **10 → 8**: 1 cclk transition.

## CTIA vs GTIA detection

Read `$D014` (PAL detect):

- **NTSC GTIA**: %1111 ($0F).
- **PAL GTIA**: %0001 ($01).
- **SECAM**: %0001 ($01).

Bits 0 and 4-7 are *not* reliable across chip revisions.  Use only
bits 1-3 of `$D014` for detection.

CTIA returns the same value as GTIA but **PRIOR bits 7:6 do
nothing** on CTIA.  To detect CTIA-vs-GTIA, write a non-zero value
to PRIOR[7:6], display a mode-F line, and read it back — only GTIA
will produce the special modes.

## ANx bus encoding

The 3-bit bus from ANTIC to GTIA encodes:

```
%000  BAK         (display background)
%001  vsync       (vertical sync pulse)
%010  HB + lores  (horizontal blank for lo-res rows)
%011  HB + hires  (horizontal blank for hi-res rows)
%100  PF0 / %00   (playfield colour 0, or low-res pixel value 0)
%101  PF1 / %01
%110  PF2 / %10
%111  PF3 / %11
```

This is how GTIA knows whether it's in display, blanking, or
sync — and which playfield colour to apply.

## PAL vs NTSC GTIA differences

PAL GTIA uses 4 delay taps to produce 90° spacing for the swinging
colour burst (135° / 225° per PAL spec).  This sacrifices hue
accuracy:

- Wide jumps between hues 6/7 and 10/11 on PAL.
- Hues 3 and 10 use different inverter settings on even/odd lines
  → lose colour when the colour-delay adjustment is near zero.
- Hues 1 and 15 are always the same regardless of colour
  adjustment.

PAL hue 1 is orange; NTSC hue 1 is yellow-green.  This is why
"hue 1 backgrounds" look different on the two systems.

## Code patterns

### Loading sprite data with DMA

```
    lda #$08            ; PMBASE = $0800
    sta pmbase
    lda #%00111100      ; DMACTL: 1-line P/M, players + missiles,
                        ; normal playfield
    sta dmactl
    lda #%00000011      ; GRACTL: missile + player output enable
    sta gractl
```

### Per-row sprite repositioning in DLI

```
dli:
    pha
    sta wsync           ; wait for HSYNC
    lda new_hpos
    sta hposp0          ; new column for this scanline
    pla
    rti
```

### Reading collisions after VBLANK

```
vbi:
    lda p0pf            ; player 0 hit playfield?
    and #$04            ; mask PF2 bit
    beq no_hit
    jsr handle_hit
no_hit:
    sta hitclr          ; clear all collisions for next frame
    ...
```

### Detecting NTSC vs PAL

```
    lda pal_flag
    and #$0E            ; mask bits 1-3 (the reliable ones)
    bne is_ntsc
    ; is PAL
```

## See also

- [antic.md](antic.md) — how the pixel stream gets to GTIA.
- [pokey.md](pokey.md) — POT-line reads (overlap GTIA range only
  in older docs; POKEY POTs are at $D200-$D207).
- [register-map.md](register-map.md) — complete bit-by-bit register
  reference.
