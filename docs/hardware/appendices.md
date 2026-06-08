# Appendices

Low-level reference material that didn't fit cleanly into any
single chip's documentation: polynomial counter math, disk/tape
physical formats, video signal models, audio analog behaviour,
and firmware checksums.

## A. Polynomial counters

POKEY's "distortion modes" are built on **linear feedback shift
registers** (LFSRs) of various lengths.  GTIA uses similar
shifters for some random-ish effects.

### Definitions

An n-bit LFSR is a shift register where each clock cycle:

1. The register shifts right by one bit.
2. The new high bit is computed as XOR of selected register
   positions (the "taps").

The polynomial describes which positions are tapped — e.g.
`x⁹ + x⁴ + 1` means "tap bits 9 and 4, feed back to bit 1".

### POKEY's shift registers

| LFSR  | Period   | Polynomial   | Use                               |
|-------|----------|--------------|-----------------------------------|
| 4-bit | 15       | x⁴+x+1       | "Square wave" tone option         |
| 5-bit | 31       | x⁵+x²+1      | Gates other LFSRs in some modes   |
| 9-bit | 511      | x⁹+x⁴+1      | "Noise" if AUDCTL D7 set          |
| 17-bit| 131,071  | x¹⁷+x¹²+1    | Default "noise" mode              |

### Non-maximal counters

The POKEY hardware in some configurations produces **non-maximal
LFSR sequences**:

- 5-bit counter actually has period **28** instead of 31.
- 7-bit counter (used elsewhere) has period **114** instead of 127.

This is due to how POKEY gates the registers — the taps don't
quite reach the maximal sequence.

### Lockup avoidance

An all-zero register state in an XOR-feedback LFSR (or all-one in
XNOR feedback) would freeze the shifter at that value forever.
POKEY's hardware **forces at least one bit on** at reset to
guarantee the LFSR starts in a valid state.

### Simulating poly-9 in C

```c
unsigned v = 1;  // any non-zero value
v = (v >> 1) + (((v << 8) ^ (v << 3)) & 0x100);
```

This computes one step of the 9-bit LFSR with tap polynomial
x⁹ + x⁴ + 1.

### Seeking to arbitrary positions

To jump N steps in O(log² N) time:

1. Precompute powers of the shift matrix: M¹, M², M⁴, M⁸, ...
2. Express N as a sum of powers of 2.
3. Multiply the corresponding precomputed matrices together.

This is how Altirra fast-forwards POKEY state during save/load.

## B. Disk physical format

### Geometry

```
Format       Capacity  Track / sector layout                Encoding
SD           90 KB     40 × 18 × 128 B                      FM
ED           130 KB    40 × 26 × 128 B                      MFM
DD           180 KB    40 × 18 × 256 B                      MFM
DSDD         360 KB    40 × 18 × 256 B × 2 sides            MFM
```

48 tpi (tracks per inch).

### Index pulse

**Index is NOT used by Atari hardware.**  Tracks may begin at any
angular position relative to the index hole; the formatter just
needs to know when to stop and start.

Format creates inter-track skew so sector 1 of each track is at
a different angular position — this gives time for the head to
settle after a step before reading sector 1.

### Bit cell encoding

Pair = clock cell + data cell.

```
1 (data)  →  flux transition during the data cell
0 (data)  →  no flux transition
```

MSB-first.  No framing bits — synchronisation is via special
"sync" bytes with non-data clock patterns.

### FM encoding (Single Density)

```
Bit cell:      4 µs at 288 RPM
Cells/rev:     ~52,000
Raw bytes/track: ~3,250

Clock cells:   Always 1 normally.
Special pattern $C7: some clocks 0, marks address/data fields.
  Byte reads $FF normally but $C7 for marks.
```

Sync at byte level (no separate sync bytes like MFM).

### MFM encoding (Enhanced and Double Density)

```
Bit cell:      2 µs at 288 RPM
Cells/rev:     ~104,100
Raw bytes/track: ~6,500

0 in clock cell only if both adjacent data cells = 1.

Sync = 3 × $A1 bytes with clock pattern $0A
        → combined shift pattern $4489 hex
```

### FDC capture range (1050)

```
83% to 127% of nominal FM bit period
86% to 122% of nominal MFM bit period
```

Tolerates ±5% spindle speed variation.

### Address field format

Track + head + sector + length + 2-byte CRC.

**FM**:
```
$00 × ≥4   (required pre-amble, all-zero data bits)
$FE        IDAM (clock pattern $C7)
4 bytes    ID (track, head, sector, length)
2 bytes    CRC-16
```

**MFM**:
```
3 × $A1    Sync (clock pattern $0A → combined $4489)
$FE        IDAM (clock pattern $0A — normal)
4 bytes    ID
2 bytes    CRC-16
```

### Length field interpretation

Only D1:D0 of the length byte are used by the FDC:

```
0  =  128 bytes per sector
1  =  256 bytes
2  =  512 bytes
3  =  1024 bytes
```

D7:D2 are ignored.

### Head/side check on FDC family

```
WD179X / WD279X    Check head/side if requested in command byte
                   (D1, D3 bits of command).
WD1771 / WD1795    Do NOT check head/side.
WD1797 / WD2795    External side-select pin only.
WD2797             D1 bit of command selects side compare.
```

This is why the 1050 rev L uses command `$88` instead of `$80`
to disable 2793 side-compare for 2797 compatibility.

### Data field format

DAM byte (Data Address Mark):

```
$FB    Normal data
$F8    Deleted data       (Atari treats as error)
$F9-FA Custom DAMs        (used by copy protection)
```

**FM** sequence:
```
$C7-clock DAM (one of $F8-$FB)
Data bytes
2 bytes CRC-16
```

**MFM** sequence:
```
3 × $A1 sync
DAM
Data bytes
2 bytes CRC-16
```

**1771 supports all 4 DAM types** ($F8-$FB).
**179X / 279X / 1772 only read bit 1** → treat $F8 and $F9 as
the same (deleted); $FA and $FB as the same (normal).

### 810 data bus inversion

The 810 has an **inverted data bus** between the CPU and FDC.
Data on the disk is inverted from what the firmware writes; but
sync bytes, address fields, and CRC are not inverted (the FDC
generates them).

### CRC-16

Polynomial: `x¹⁶ + x¹² + x⁵ + 1` ($11021 in hex).

```
Initial value: $FFFF
MSB-first
Stored MSB-first
```

**FM**: CRC covers IDAM + 5 data bytes (address) or DAM + 128
bytes (data field).

**MFM**: CRC covers 3 × $A1 + IDAM/DAM + payload (8 bytes for
address, 132 for data).

### Reference CRCs for verification

```
SD track 0 sector 1 (all-zero data):
  Address CRC: $D2C3
  Data CRC:    $A580

ED track 0 sector 1 (all-zero data):
  Address CRC: $EA2D
  Data CRC:    $9A17
```

## C. Tape physical format

### FSK encoding

```
Data bit 1: 3,995 Hz tone (POKEY 64 KHz / divisor 8)
Data bit 0: 5,327 Hz tone (POKEY 64 KHz / divisor 6)
```

Vaguely phase-coherent (timers toggle a common output FF).

### Bit rates

- **600 baud** default.
- **900 baud** possible with lower error tolerance.

**FSK tones are fixed** — they match analog filters in the 410 /
1010 cassette unit.  Cannot be changed without modifying the
cassette deck.

### Byte format

Standard async serial:

```
1 start bit + 8 data bits LSB-first + 1 stop bit, no parity
```

**Start bit may be delayed** by an additional mark tone (one-bit
encoding).

### Arbitrary binary data

For non-standard cassette protocols (turbo loaders, etc.):

- **TX**: SKCTL force-break bit (D7) — manually drive the
  output line.
- **RX**: SKSTAT direct input bit (D4) — read the input line
  in real-time.

### OS cassette convention (C: handler)

```
Leader / inter-record gap (silence)
2 × $55 sync bytes
Control byte
Data frame
Checksum
```

This is the OS convention — the hardware just needs correct FSK +
any bit stream.

### FSK decoding algorithms

Four common methods, in increasing order of robustness:

1. **Zero-crossing**: count zero crossings in a window, decide
   bit based on rate.  Simple but sensitive to DC bias and noise.
2. **Peak detection**: locate signal peaks rather than zero
   crossings.  Less DC-sensitive; helps with SIO turbo (low
   frequencies).
3. **Sliding DFT** (best balance of cost / quality):
   - 24-point DFT at 31.96 KHz (1.79 MHz / 56).
   - 1.33 KHz bin width.
   - Bins 3 and 4 centered on 4 KHz and 5.3 KHz.
   - Recurrence: `X_k(i+1) = X_k(i) + (x_{i+N} - x_i) * rotation`.
   - Counter-rotate to cancel cumulative phase.
4. **Quadrature demodulation**: shift FSK midpoint to 0 Hz, LPF,
   multiply by conjugate offset by 1 sample, sign of phase delta
   gives the bit.  **Less effective for degraded tapes** — signal
   dropouts make phase haywire.

### Async serial decode

```
1. Wait for 1 → 0 edge (start bit).
2. Sample center after ½ bit time (verify it's still 0).
3. Sample 8 data bits at full bit-time intervals.
4. Sample stop bit.
```

Pre-filter for noise.  Baud is known within ±5%; sync bytes can
be used to count actual pulse widths and refine.

## D. NTSC video model

### Encoding

```
Y (luminance) + chroma via 3.58 MHz subcarrier QAM
1 lo-res pixel = one cycle of color clock
1 hi-res pixel = half cycle of color clock
228 colour clocks per scanline
```

### YIQ ↔ RGB matrix

```
R = Y + 0.956 I + 0.621 Q
G = Y - 0.272 I - 0.647 Q
B = Y - 1.107 I + 1.704 Q
```

YUV is 33° rotation from YIQ.

### Hue 1 is special

Doubles as **colour burst at 180° in U-V** (-57° in I-Q).  This
hue is **determined solely by the display**, not by the GTIA
colour-delay adjustment.

### Luminance DAC quirks

```
LUM0 = 36 KΩ      Bit 0
LUM1 = 18 KΩ      Bit 1  (matched 2:1 with LUM0)
LUM2 = 9.1 KΩ     Bit 2  (slight mismatch)
LUM3 = 4.7 KΩ     Bit 3  (OFF by larger amount)
```

The mismatch on LUM3 means luma values 8-15 are **visibly darker**
than a perfect 2× progression would suggest.

### No NTSC pedestal

GTIA outputs **luma 0 = 0 IRE** (blacker-than-black) rather than
the NTSC-spec 7.5 IRE.  This produces slightly darker blacks with
faint hue shifts.

### NTSC saturation by model

```
800XL    23.9 %
130XE    23.3 %
800      35.0 %   (weaker luma signal → more saturated colours)
400      30.6 %
```

### Gamma

NTSC reference gamma: 2.2 or 2.22.  sRGB is similar but has a
different linear section + 2.4 power.  **Conversions between YIQ
and RGB must happen in gamma space, not linear** — otherwise
colours come out muddy.

### Colour correction for modern displays

NTSC RGB primaries differ from sRGB primaries (small shifts;
most noticeable in graphics-mode 0 blue).  Correct via:

```
NTSC RGB  →  XYZ (using NTSC primaries matrix)
XYZ       →  sRGB (using sRGB primaries inverse matrix)
```

### NTSC artifacting

Hi-res alternating intensity → 3.58 MHz component → false
colours.

**Colour is determined by the OFFSET between luma pixels and the
subcarrier**, which varies by model:

```
800     0.132 µs (170° phase)
800XL   0.251 µs (323° phase)
130XE   0.185 µs (238° phase)
```

This is why "the same hi-res image looks different colours on
different Ataris".

### Altirra artifacting pipeline (for emulators)

1. Hue → 3.58 MHz oscillator.
2. Brightness → luma pulse.
3. Multiply: produces composite-style signal.
4. Split luma / chroma.
5. Multiply chroma by cos / sin.
6. Resample 4 × Fsc → 2 × Fsc.
7. Decode matrix → R-Y / G-Y / B-Y.
8. Add Y → RGB.

Pre-computed impulse responses for 256 palette entries × 2 phases
make this practical at full frame rate.

## D2. PAL video model

### Colour encoding differences

- **V axis is inverted on alternating scanlines** — cancels
  small phase errors.
- Two decode methods:
  - **Delay-line chroma blend**: averages previous and current
    line.  Standard PAL TV.
  - **Ignore**: alternating stripes visible.  Cheap monitors.
- **Swinging colour burst** at 135° / 225° (vs NTSC's 180°).
- PAL GTIA adds a 90° phase shift.

### PAL hues

- **Hue 1 is orange** (vs NTSC yellow-green).
- 4 delay taps produce 90° spacing for the swinging burst.
- Sacrifices hue accuracy via uneven phase steps.
- Wide jumps between hues 6/7 and 10/11.
- **Hues 3 and 10 use different inverter settings on even/odd
  lines** → lose colour when delay is near zero (averaging
  opposite chroma vectors).
- **Hues 1 and 15 are always the same** regardless of colour
  adjustment.
- PAL ideal colour adjustment is **narrower** than NTSC: 18-19°
  vs 22.5-27.5° per tap.

### PAL hi-res artifacting

Subcarrier advances **5/8 cycle per hi-res pixel** (vs 1/2 on
NTSC).  → **8-pixel pattern** needed (vs NTSC's 2-pixel).

Simulation: 8 horizontal phase banks × 2 V phases.

### Interlace

**ANTIC cannot do true interlace** — line counts are hardcoded
262 (NTSC) / 312 (PAL) lines per field, with no half-line
shifts.  The "last-line-hires bug" can fool some displays into
treating two consecutive fields as interlaced, but this isn't
real progressive-frame interlace.

## E. Analog audio model

### Signal path

```
POKEY 4 channels
     ↓
Sum (raw analog)
     ↓
Amp 1 (AC-coupled HP filter, τ = 2.6 ms)
     ↓
External sum point  ← GTIA CONSOL D3
                    ← SIO audio
                    ← PBI audio
                    (these bypass Amp 1's HP filter)
     ↓
Amp 2 (AC-coupled HP filter, τ = 24.7 ms — slower)
     ↓
Monitor jack
```

### POKEY raw audio

4-channel sum.  Each channel = XOR(timer, noise, flip-flop,
HP-XOR) × volume DAC.

**Unbalanced output**: all channels off → +5 V.  Increasing
audio output **lowers** the voltage.

### Per-channel DAC (4 bits)

Volume-bit voltage drops:

```
Bit 0 (volume 1):  -0.12 V
Bit 1 (volume 2):  -0.26 V
Bit 2 (volume 4):  -0.56 V
Bit 3 (volume 8):  -1.12 V
```

(Each ±0.01 V tolerance.)

**Gap between bits 1 and 2 is most pronounced** in volume-ramp
signals — values 1, 2, 3 sound close, but 3 → 4 is a bigger
step.

### Non-linear saturation

Applied to the SUM signal, not per channel:

```
Linear up to total volume 12
Compression begins at ~30

y = 2.171 * x                                      for x ≤ 0.14
y = 2.171 * (0.14 + (1 - e^(-2.85*(x-0.14))) / 2.85)  for x ≥ 0.14
```

**Channels with constant non-zero output** (volume-only mode,
or a stalled timer) **bias the saturation behaviour of the other
channels** into the non-linear region.  DC is not cancelled
until Amp 1's HP filter.

### Amp 1 HP filter

τ = 2.6 ms.

Discrete form:
```
y_{n+1} = y_n + (x_n - y_n) * (1 - e^{-1/(τ * f_s)})
```

At 48 KHz sample rate, decay coefficient ≈ 0.992 (0.8 % per
sample).

This filter **removes DC quickly** and converts square pulses
into exponential decay curves.  **Most responsible for limiting
bass from POKEY** — anything below ~60 Hz is significantly
attenuated.

### Amp 2 HP filter

τ = 24.7 ms (about 10× slower than Amp 1).

Visible as a slow decay on CONSOL bit 3 square wave on 800XL
output (the bit-3 click takes a noticeable fraction of a
second to settle).

### Mild overshoot

Amp 1's faster decay crosses zero **before** Amp 2's slower
decay cancels.  This produces a small overshoot transient
on percussive sounds.

### Dynamic clamping (asymmetric)

Amp 2 clips at high amplitudes:

```
Normalised range  ≈  [-0.50, +0.65]
```

**Clamp is on Amp 1's output (dynamic peaks)**, not on the raw
volume sum.  A single channel at 0-15 doesn't clip.  Momentary
total volume of 40-60 shifts the reference voltage and produces
a low-level "clamp on return" artifact when channels go silent.

### Final output

Direct to the monitor jack.  **No low-pass anti-alias filter**
(unlike the Amiga's 7 KHz cutoff).  15 KHz POKEY content at full
amplitude.  Higher frequencies (60-120 KHz aliasing) attenuated
but present.

## F. Firmware database

Selected CRC32 checksums for ROM identification:

### 5200

```
4-port BIOS (common)                4248D3E3   ATARI5200.ROM
2-port BIOS (PAL block hack)        C2BA2613
```

### 400 / 800

```
OS-A NTSC                           C1B3BB02   10,240 bytes, first
OS-B NTSC                           0E86D61D   most common, fixed SIO/VBI
OS-B NTSC Xformer                   3E28A1FE   modified — limits RAM
                                                to 52 KB, disables PIA
                                                DDRA init; breaks Cavern
                                                of Mars
```

### XL / XE / XEGS (all 16 KB)

```
1200XL OS                           C5C11546   ATARI1200XL.ROM
XL/XE OS v2                         1F9CD270   ATARIXL.ROM
                                                (widest compat, 600/800XL)
XEGS OS v3                          29F133F7   removes 1200XL keys,
                                                adds 130XE self-test,
                                                SIO bug fix
XEGS OS v4                          1EAF4002   ATARIXEGS.ROM
                                                (Missile Command, detached
                                                 keyboard)
XEGS combined ROM 32 KB             D50260D1   MC + BASIC C + XEGS v4
```

### BASIC

```
Rev A                               4BEC4DE2
Rev B                               F0202FB3   notorious program-bloat bug
Rev C                               7D684184   ATARIBAS.ROM
                                                (most common, internal in XE)
```

### Game

```
Missile Command (original)          D2E36392   hardcodes OS-B keyboard
                                                table → broken on XL/XE/XEGS
Missile Command (XEGS)              BDCA01FB   uses XEGS keyboard table
```

### Disk firmware

```
810 rev B                           19227D33
810 rev C                           0896F03D
810 rev E                           AAD220F4
815                                 1527D542
1050 rev E                          F9A7AFB2
1050 rev H                          6D9D589B
1050 rev J                          91BA303D
1050 rev K                          3ABE7EF4
1050 rev L                          FB4B8757
```

### Printer firmware

```
820                                 79E0FEA4
1025                                46D194B4
1029 English                        19C4F811
1029 Polish                         F59D137C
```

## G. CPU opcode encoding notes

Standard 6502 opcodes plus 65C02 and 65C816 additions.

### 65C02 additions

- **BRA** (branch always).
- **DEC A / INC A** ($3A / $1A) — accumulator-mode increment.
- **JMP (abs,X)**.
- **BIT #imm** ($89) — **does NOT set N or V** (unlike other
  BIT modes).
- **STZ** (store zero).
- **PHX / PHY / PLX / PLY** (push/pull X, Y).
- **TRB / TSB** (test+reset / test+set bits in memory).

### 65C816 additions

- **BRL** (long branch, 16-bit offset).
- **JML / JSL** (long jump / call, 24-bit address).
- **RTL** (return long).
- **MVN / MVP** (block-move forward / reverse).
- **REP / SEP** (clear / set status bits — controls M / X widths).
- **TCD / TCS / TDC / TSC** (transfer accumulator to/from direct
  page / stack pointer).
- **XBA** (exchange A high and low bytes).
- **XCE** (exchange Carry and Emulation flag — toggles 6502
  emulation vs native 16-bit mode).
- **TXY / TYX** (transfer X to Y / Y to X).
- **PEA / PEI / PER** (push effective address / indirect /
  relative).
- **PHB / PHD / PHK / PLB / PLD** (push/pull Bank, Direct page,
  K registers).
- **STP** (stop processor).
- **WAI** (wait for interrupt).
- **COP** (coprocessor call).
- **WDM** (reserved opcode for future).

### Flag column convention

In the canonical Table 110 (W65C816S datasheet style):

```
0  Forced to 0
1  Forced to 1
X  Modified by the instruction
S  Unmodified but behaviour depends on its value
   (blank = unaffected)
```

Flag order: **N V M X D I Z C**.

The M and X flags only exist in 65C816 native mode; they're
hardwired to 1 in 6502-emulation mode.
