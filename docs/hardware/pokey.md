# POKEY

POKEY (POtentiometer and KEYboard chip) is the most overloaded chip
in the Atari 8-bit.  It provides:

1. **4-channel audio** with programmable distortion, channel-linking
   for 16-bit timers, and a high-pass filter.
2. **Serial port** for the SIO bus.
3. **Keyboard scan** of the built-in 6×6 matrix.
4. **Paddle / pot counters** for analog inputs.
5. **Random number generator** (a 17-bit LFSR continuously running).

All five functions share the same register set at `$D200`-`$D20F`,
with read and write giving different meanings at most addresses.

## Registers ($D200-$D20F)

### Write side

| Addr  | Name   | Function |
|-------|--------|----------|
| $D200 | AUDF1  | Voice 1 frequency divisor |
| $D201 | AUDC1  | Voice 1 distortion + volume |
| $D202 | AUDF2  | Voice 2 frequency divisor |
| $D203 | AUDC2  | Voice 2 distortion + volume |
| $D204 | AUDF3  | Voice 3 frequency divisor |
| $D205 | AUDC3  | Voice 3 distortion + volume |
| $D206 | AUDF4  | Voice 4 frequency divisor |
| $D207 | AUDC4  | Voice 4 distortion + volume |
| $D208 | AUDCTL | Global audio control |
| $D209 | STIMER | Strobe — restart all timers, force outputs to 0 |
| $D20A | SKRES  | Strobe — clear SKSTAT framing-error bits 5-7 |
| $D20B | POTGO  | Strobe — start paddle scan cycle |
| $D20D | SEROUT | Serial output data byte |
| $D20E | IRQEN  | IRQ enable bits |
| $D20F | SKCTL  | Serial / keyboard / pot control |

### Read side

| Addr  | Name   | Function |
|-------|--------|----------|
| $D200 | POT0   | Paddle 0 count (1-228) |
| $D201 | POT1   | Paddle 1 count |
| $D202 | POT2   | Paddle 2 count |
| $D203 | POT3   | Paddle 3 count |
| $D204 | POT4   | Paddle 4 count |
| $D205 | POT5   | Paddle 5 count |
| $D206 | POT6   | Paddle 6 count |
| $D207 | POT7   | Paddle 7 count |
| $D208 | ALLPOT | Bit-per-paddle: 1 = pot still charging |
| $D209 | KBCODE | Last key scancode |
| $D20A | RANDOM | 8 random bits from poly counter |
| $D20D | SERIN  | Serial input data byte |
| $D20E | IRQST  | IRQ pending status (inverted: 0=pending) |
| $D20F | SKSTAT | Serial / keyboard status |

## Audio

### Voice channels

Each of the four voices (AUDF1/AUDC1 ... AUDF4/AUDC4) has a 16-bit
frequency divisor (via channel-linking) or 8-bit per-channel, and
an 8-bit control byte.

AUDCn bit layout:

```
D7:D5  Distortion mode (8 options)
D4     Volume-only mode (1 = ignore shifter, output is steady)
D3:D0  Volume 0-15
```

### Distortion modes

```
%000  Poly-5 AND poly-17 (or poly-9 if AUDCTL D7 set) — "noise"
%001  Poly-5 only        — 5-bit periodic, sounds like a buzzer
%010  Poly-5 AND poly-4
%011  Poly-5 AND (poly-17 or poly-9)
%100  Poly-17 only       — full white noise
%101  Pure tone          — derived from timer, no polynomial
%110  Poly-4 only        — 4-bit periodic, short tonal pattern
%111  Poly-17            — same as %100 (different gate)
```

The "polynomials" are LFSRs running continuously:

- Poly-4: 15-step period (so a 4-step repeating pattern)
- Poly-5: 31-step (used to **gate** other polys for noise variants)
- Poly-9: 511-step  (AUDCTL D7 selects this over poly-17)
- Poly-17: 131071-step (full noise)

### AUDCTL ($D208)

```
D7  Use poly-9 instead of poly-17 (changes "noise" character)
D6  Channel 1 high-pass filter (gates ch1 by ch3)
D5  Channel 2 high-pass filter (gates ch2 by ch4)
D4  Link channels 1 and 2 (16-bit timer: AUDF1 low, AUDF2 high)
D3  Link channels 3 and 4 (16-bit timer: AUDF3 low, AUDF4 high)
D2  Channel 3 uses 1.79 MHz clock
D1  Channel 1 uses 1.79 MHz clock
D0  Base clock 15 KHz (vs default 64 KHz)
```

### Frequency formula

```
freq_Hz = base_clock / (2 * (AUDF + M))

where
  base_clock = 64 KHz  (default, AUDCTL D0 = 0)
             = 15 KHz  (AUDCTL D0 = 1)
             = 1.79 MHz (AUDCTL D1 for ch1, D2 for ch3)
  M = 1 for fast clock (1.79 MHz)
    = 4 for the slow clocks (64 KHz, 15 KHz)

Linked timer (D4=1):
  effective AUDF = AUDF_low + AUDF_high * 256
```

### High-pass filter

When AUDCTL D6 is set, channel 1's output is **XOR'd with the
delayed output of channel 3**.  This produces a "high-pass" sweep
effect: when channels 1 and 3 are at the same frequency, the XOR
cancels and channel 1 is silent; as their frequencies drift apart,
audible beats appear.

D5 does the same thing for channel 2 vs channel 4.

### Two-tone mode

Setting SKCTL D3 ("force break" in the data sheet, "two-tone" in
practice) and linking channels 1+2 makes POKEY produce **FSK** —
frequency-shift keying — gated by the serial output bit.  This is
how the Atari cassette protocol works:

```
SEROUT data bit = 0 → POKEY emits AUDF1 frequency
SEROUT data bit = 1 → POKEY emits AUDF2 frequency
```

The Atari 410 / 1010 cassette deck has filters tuned for 5,327 Hz
(bit 0) and 3,995 Hz (bit 1).  POKEY achieves these with
`AUDF1=$05` and `AUDF2=$07` against the 64 KHz clock.

## Serial port

POKEY's serial port is the heart of the SIO bus.  Format:

- 1 start bit (always 0).
- 8 data bits, LSB first.
- 1 stop bit (always 1).
- No parity.

Baud rate is derived from POKEY's internal timer chain:

```
Baud = base_clock / (2 * divisor * 10_bits_per_byte)
```

Standard SIO speed uses **POKEY divisor `$28`** which gives:

- NTSC: 19,040 baud (vs nominal 19,200 — close enough).
- PAL: 18,866 baud.

Other useful divisors:

```
Divisor   Baud (NTSC)   Use
$28 (40)  19,040        Standard SIO
$10 (16)  38,908        XF551 / Indus high-speed
$0A (10)  52,640        US Doubler high-speed
$06 (6)   68,837        SuperSynchromesh / 1050 Turbo
$00 (0)   127,840       Fastest internal (requires special routine)
```

### IRQ sources

POKEY can generate IRQs from 8 sources, all routed through the
6502 IRQ line:

```
Bit  Source                            VIMIRQ dispatches to
---  -------------------------------   --------------------
D7   Break key pressed                 VBREAK ($0206/07)
D6   Keyboard data ready               VKEYBD ($0208/09)
D5   Serial input data ready           VSERIN ($020A/0B)
D4   Serial output buffer empty        VSEROR ($020C/0D)
D3   Serial output transmit complete   VSEROC ($020E/0F)
D2   Timer 4 underflow                 VTIMR4 ($0214/15)
D1   Timer 2 underflow                 VTIMR2 ($0212/13)
D0   Timer 1 underflow                 VTIMR1 ($0210/11)
```

Each source is enabled by writing the corresponding bit to IRQEN
(`$D20E` write).  Writing 0 to a bit:

- Disables that source.
- Clears any pending interrupt for that source.

Reading IRQST (`$D20E` read) returns the **inverted** state — 0
means "this source has fired and is waiting to be serviced".

### IRQ race conditions

**Bit 3 (transmit complete) is NOT latched.**  It always reflects
the *current* state of the transmit shift register.  Disabling
IRQEN bit 3 does not clear IRQST bit 3 — it just gates the IRQ
output.  Code must check bit 3 against the *expected* state, not
treat it as a one-shot.

Multiple IRQ sources can fire on the same CPU cycle.  POKEY has
**no hardware priority** — software in VIMIRQ decides which source
to service first.  A common pattern:

```
vimirq:
    pha
    txa
    pha
    lda irqst         ; (inverted: 0=pending)
    pha
    eor #$FF          ; flip back to normal sense
    tax
    lda irqen
    sta save_irqen
    eor #$FF
    and irqst         ; mask of sources that fired AND were enabled
    ; ... decode and dispatch ...
```

### A cartridge that silences IRQs

A common pattern in arcade ports (River Raid does this):

```
irq_handler:
    pha
    lda #$00
    sta irqen         ; disable all sources
    pla
    rti
```

The cartridge drives its own timing from the VBI and never lets
POKEY-driven IRQs run.  The IRQ vector is installed defensively
to defuse stray interrupts.

## Keyboard scan

POKEY scans a 6×6 keyboard matrix continuously during HBLANK.  Keys
report through KBCODE (`$D209` read), which holds the **last key
pressed** (not currently held — see SKSTAT for that).

```
KBCODE bits:
  D7    Control key state (1 = depressed)
  D6    Shift key state (1 = depressed)
  D5:D0 Scan code 0..63 (specific key in matrix)
```

The scan code values are non-obvious — there's no "ASCII-like"
ordering.  Code that needs character translation must go through
the OS keyboard table (`$F800`-`$F87F` on most XL/XE OS revisions).

### SKCTL bits relevant to keyboard

```
D6:D5  Serial clock mode (external clock for MidiMate at 31250 baud)
D4     Async receive enable
D3     Two-tone (cassette FSK) mode
D2     Fast pot scan (2 scanlines instead of 228)
D1     Keyboard scan enable
D0     Keyboard debounce enable
```

### SKSTAT bits

```
D7  Frame error (0 = err)
D6  Keyboard overrun
D5  Serial input overrun
D4  Serial input data line (real-time bit)
D3  Shift key currently held (0 = depressed)
D2  Any non-modifier key currently held (0 = depressed)
D1  Serial input shift register busy
D0  Always reads 1
```

### Phantom key issue

The 6×6 matrix has no diodes, so pressing 3 keys can cause "ghost"
detections of a 4th key.  Specifically, **Control + L + 9** is the
combination most commonly mis-detected as BREAK.  Avoid this
combination if your software cares about avoiding spurious BREAK
events.

## Paddle / POT lines

POT0-POT7 (read at `$D200`-`$D207`, sharing addresses with AUDFn
writes) provide 8-bit analog values from external resistive
inputs.

Mechanism:

1. POTGO (`$D20B` write strobe) discharges the timing capacitor on
   each POT line.
2. POKEY then counts scanlines while the capacitor charges through
   the external pot (typically 1 MΩ, with 0.047 µF cap).
3. When voltage threshold is reached, the count is latched into
   POTn.  ALLPOT bit n clears.

Counts range 1-228 over a paddle's full rotation (228 = one full
scanline scan during the 228-scanline NTSC frame).

### ALLPOT

`$D208` read returns a bit-per-channel mask of which POTs are
**still charging** (= 1).  Code waits for ALLPOT to clear before
reading POTn values.  Don't read POTn while ALLPOT bit n is set —
the value is mid-conversion.

### Fast pot scan

Set SKCTL bit 3 to enable **fast pot scan**: POKEY samples each
POT line in 2 scanlines instead of 228.  This works only for
inputs that *ground* the line (digital input, like the CX-21/23/50
keypad), not for actual paddles (which need the full RC charge
curve to be measured).

The trick: with fast scan, if a line is grounded the count
latches at ~1; if not grounded, the count remains $E4 (228) —
giving a digital read at high speed.

## Random number generator

`$D20A` read returns 8 bits from the polynomial counter chain
(poly-17 by default, poly-9 if AUDCTL D7 is set).  The value
shifts right by 1 bit every machine cycle, so consecutive reads
give different values.

**Properties**:

- Sequence is **fully deterministic** — same boot sequence
  produces same RANDOM stream until something perturbs the
  polynomial counter (writes to STIMER, audio setup changes that
  affect the polynomial state).
- Code that needs user-driven randomness reads RANDOM at a moment
  determined by user input — e.g., on a button press.
- The value `$00` is **unique** in poly-17; every other value has
  two LFSR states that produce it.

## Resets and timing strobes

### STIMER ($D209 write)

Writing **any** value to STIMER restarts all audio timer counters
and forces all output flip-flops to 0.  Used to:

- Synchronise multiple voices at the start of a note.
- Reset accumulator phase before a tightly-timed audio effect.

Note: the data sheet describes STIMER's effect on channels in
reverse order from the actual hardware — bit position vs. channel
number are swapped.

### SKRES ($D20A write)

Strobe to clear the framing-error / overrun bits 5-7 of SKSTAT.
Used after the serial input recovers from a corrupted frame.

## SKCTL = $00 initialisation

Writing `$00` to SKCTL puts POKEY into a **special initialisation
state** that resets internal flip-flops cleanly.  The OS does this
during cold start before configuring SKCTL for normal operation.

Many cartridges replicate this dance:

```
lda #$00
sta skctl           ; reset state
ldx #$03
stx skctl           ; normal keyboard scan + 2-tone serial
```

## Cassette I/O

The 410/1010 cassette uses POKEY's serial port driven by audio
channels:

- **Recording** (computer → tape): two-tone FSK mode (SKCTL D3),
  with serial output gating between AUDF1 and AUDF2 frequencies.
- **Playback** (tape → computer): the cassette deck demodulates
  FSK into a square wave that drives POKEY's serial input clock.

Default cassette rate: 600 baud (some software pushes 900 baud
with reduced reliability).

The cassette protocol over this raw stream:

- 1 start bit + 8 data bits + 1 stop bit per byte (standard async).
- Record headers contain 2 × `$55` sync bytes + control byte +
  data frame + checksum.
- Inter-record gaps are silent (no FSK signal).

## See also

- [pia-sio.md](pia-sio.md) — the SIO bus and command protocol.
- [register-map.md](register-map.md) — exhaustive bit-level
  reference.
- [appendices.md](appendices.md) — polynomial counter math, FSK
  decoding algorithms, audio model.
