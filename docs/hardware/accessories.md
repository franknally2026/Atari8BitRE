# Accessories and peripherals

Non-disk peripherals: controllers, printers, modems, cassette,
and various other external devices.

## Controllers and input devices

### Joystick (CX-40)

The iconic 4-direction digital + button stick.  PIA bits are
**active-low** (0 = direction held).  No diodes inside, so
opposing directions can register simultaneously.

Trigger goes to GTIA TRIGn (one bit per joystick port).

### Paddle (CX-30)

330° rotation knob + button.  Inside: 1 MΩ pot + 0.047 µF cap.

Range: 1-228 in POT0-POT7 registers — POKEY counts scanlines
during the RC charge cycle initiated by POTGO.  Full clockwise
rotation gives ~1, full counter-clockwise gives ~228.

The CX-30 actually has **two paddles in one housing** (each pot is
half of a stereo connector).  The button arrangement:

- **Lower paddle button** → joystick "left" bit on the port.
- **Upper paddle button** → joystick "right" bit.

This means paddle buttons are read through PIA's joystick port,
not GTIA's TRIG lines.

### Mouse

Two protocols:

- **Atari ST mouse**: quadrature signals XB/YB/XA/YA on PIA
  joystick lines.  Cycle: 00 → 01 → 11 → 10 → 00 (Gray code, one
  count per click).
- **Amiga mouse**: same idea but reversed order (YA / XA / YB / XB).

Software must sample at ~300 Hz to track a 100 cpi mouse moving
at 3"/s.  Faster movement requires faster sampling.

Buttons: left button → joystick trigger (port's GTIA TRIGn bit).
Right and middle buttons go to ground in the CX-40-compatible
wiring and are **unusable** without a wiring adapter.

### Light pen / light gun

Senses the CRT beam.  When the photo-pickup sees light, the
trigger line fires a pulse → ANTIC's LP input → latches PENH and
PENV (`$D40C` / `$D40D`).

```
PENH    Horizontal position (colour-clock resolution)
PENV    Vertical position (2-line resolution)
```

**Critical**: PENH and PENV are **not cleared on reset**.  PENV
might read `$FF` until the first trigger event.  Code must
explicitly initialise or check that a trigger has been seen.

PENH is delayed 30-60 counts vs. the actual GTIA position due
to pipeline delays in the pen-to-latch path.

### CX-75 Atari light pen

- 4 mm pickup aperture.
- 10 cm maximum range with a full-white pixel under the pen.
- **Tip switch on joystick UP** (bit 0 of port for J1, bit 4 of
  port for J2).

### Stack Lightpen

- Similar mechanics.
- **Tip switch on joystick LEFT** (bit 2 of port for J1, bit 6
  for J2).
- **Positive polarity** (1 = depressed, opposite of CX-75).

### CX-85 Numerical Keypad

17 keys: 4×4 grid + 1 extra column = 17.

```
PORTA 4 bits = key code
Paddle B distinguishes ESCAPE vs 0
  (both produce code 1100)
Trigger = "any key pressed"
```

### CX-20 Driving Controller

Rotary knob → Gray code on PIA bits 0/4 + 1/5 → 16 steps per
rotation.  Infinite rotation — no end stops.

Gray code sequence: `00 → 01 → 11 → 10 → 00`.  Direction inferred
from which transition fires.

### CX-21 / CX-23 / CX-50 Keyboard Controllers

4×3 matrix on joystick port.  PIA direction registers used as
**outputs**, paddle inputs sense which column is grounded by a key
press.

This is different from a regular paddle: paddles charge a cap,
keyboard controllers ground a line.  **Fast pot scan (SKCTL bit
3) works here** — see [pokey.md](pokey.md).

## XEP80 80-column interface

Plugs into joystick port 2.  Internal hardware:

- 8 KB video RAM (25 rows × 256 bytes text, or 8 KB monochrome
  graphics @ 320×200).
- NS405 processor (with 64 bytes internal RAM).
- Serial communication at **15.625 KHz baud**.

### Serial protocol

```
1 start bit + 9 data bits (bit 8 = command flag) + 1 stop bit
```

PIA bits:

- PORTA bit 0 (J2) / bit 4 (J2's high nybble) = **data out** to
  XEP80.
- PORTA bit 1 / bit 5 = **data in** from XEP80.

### Modes

- **Cursor update bytes** (1-3 bytes with bit 8 set) for fast
  cursor positioning.
- **Burst mode**: no cursor updates, host uses the busy line to
  pace.

### Display

- 12 MHz dot clock (narrower than square NTSC — not video-spec).
- **Significantly out of spec for horizontal sync** (~5 chars
  right of centre) — some monitors don't lock.
- Monochrome.

### Attribute latches

Two attribute byte registers (0 for chars with bit 7 = 0,
1 for chars with bit 7 = 1).  Attribute bits are **inverted**
(0 = enable):

```
D0  Reverse video
D1  Half intensity (NOT WIRED — datasheet feature only)
D2  Blink
D3  Double height
D4  Double width
D5  Underline
D6  Blank
D7  Block graphics
```

### Character sets

Three: ATASCII, International ATASCII, internal NS405 font.

**Pixel-mode bug**: writes are bit-reversed (firmware un-reverses
on read).  Software writing pixel data via the documented API
gets correct results; bypassing the API and writing raw values
produces reversed pixels.

**Cursor On + Cursor Blink in pixel mode** corrupts the display
— another known bug.

### Commands

`$00`-`$FF` documented commands.  Many undocumented.
`$99` = graphics mode 60 Hz reset.

### Power-on defaults

- 60 Hz text mode.
- Attributes = `$FF`.
- List mode off.
- Margins 0-79.
- RAM defaults to EOL bytes.
- Tabs every 8 columns starting at column 7.

## Atari 820 (40-column printer)

SIO device `$40`.  Write command `$57` with AUX1:

- `$4E`: normal mode (40 chars per line).
- `$53`: sideways mode (29 chars rotated 90°).

Character set: ASCII (NOT ATASCII), range `$20`-`$7E`, `$A0`-`$FE`.

Matrix: 5×7 normal, 7×7 sideways.

Hardware: 1 MHz 6507 + 6532 RIOT + 2 KB ROM at `$0800`.

## Atari 1025 (80-column printer)

SIO devices `$40` + `$42`.  Write-only with AUX1 = `$4E`,
40-byte frames; lines spliced via EOL bytes.

### Escape codes (start-of-line only)

- **CPI** (chars per inch): 16.5 / 10 / 5.
- **Line width**: S (short, 40 cols) / L (long, 80 cols).
- **LPI** (lines per inch): 6 / 8.

### Matrix

9×7 → 5×7 effective with half-dot precision (overlap).

### Status command quirk

`$53` Status **resets state**:

- 10 CPI.
- 6 LPI.
- Long mode.
- Euro chars off.
- Clears buffer.

This breaks BASIC LPRINT escape codes between lines — the OS
calls Status more often than people realise.  Workaround: use
direct SIO commands instead of going through the OS printer
driver.

Hardware: 8051 @ 7.37 MHz + 8155 + 4 K external ROM + 256 B RAM.

ESC + CTRL+W enables European / Polish character support.

## Atari 1029 (programmable printer)

SIO devices `$40` + `$45`.  Write-only with 40-byte frames.
**Ignores AUX1 mode** — mode is set via in-line escape codes.

### Status

Returns canned values `$00 / $00 / $14 / $29`.  **Resets state**
— same problem as 1025.

### Escape codes

Mid-line escape codes work (unlike 1025).

ESC + CTRL+A enables **bit-image mode**:

- 2-byte MSB-first length follows.
- 1 byte per column, 7 dots (bit 0 = bottom).
- 480 bytes = a full line.

### Underline trick

Underline via "9 LPI advance" trick: print at 9 LPI temporarily,
which produces a 1-pixel-tall horizontal stroke under the text.

Hardware: 8039 @ 10 MHz + 4 K external ROM.

### Two firmware revisions

```
English  CRC32 19C4F811
Polish   CRC32 F59D137C ($00-1A remapped)
```

## Atari 850 Interface Module

The classic external expansion box.  Adds 4 × RS-232 ports
(`$50`-`$53`) + parallel printer port (`$40`/`$41`).

### Port asymmetry

```
Port  DTR  Bidir  DSR    RTS    CTS  Notes
1     yes  yes    yes    yes    yes  Full sensing
2     yes  yes    yes    no     no   No flow control
3     yes  yes    yes    no     no
4     yes  yes    no     yes    no
```

### Bandwidth

- **All 4 ports active**: 300 baud maximum.
- **Single port**: 9,600 baud.

### Commands

```
$53  Status
$57  Write
$41  Control      (or XIO 34)
$58  Stream       (concurrent mode)
$42  Configure    (or XIO 36)
```

### Configure ($42)

```
AUX1:
  D7   Stop bits (0 = 1 stop, 1 = 2 stop)
  D5:D4  Word size (00=5, 01=6, 10=7, 11=8)
  D3:D0  Baud rate (16 rates including 9600 twice)

AUX2:
  D0  Watch CRX
  D1  Watch CTS
  D2  Watch DSR
```

### Stream

Returns 9 bytes for `$D200`-`$D208` (AUDF1-AUDCTL POKEY config) —
the host uses these to configure POKEY's serial port to match
the 850's expected baud.

### Boot protocol

Type 1 poll responds on the 26th attempt → 12-byte DCB → booter
at `$0506` → handler at MEMLO.

## Atari 835 modem

Bell 103, 300 baud.  Designed to work with the Telelink II
cartridge.

- **NOT standard SIO** — exclusively 300 baud, uses the COMMAND
  line during command bytes.
- 4 software shift registers running at 1,200 Hz, giving
  300 baud effective.
- Hardware: 8048 @ 4.032 MHz + TMS99532 modem chip.
- CRC32: D6DD4F41.
- **Validation bug**: bytes `$00`-`$7F` outside `$48`-`$5A`
  overrun the jump table → random execution.  Sending arbitrary
  data over the SIO bus to an 835 can crash it.

## Atari 1030 modem

Improved 835 + tone dialling + bootstrap loader (ModemLink).
Has "active" and "suspended" modes.

### Suspended-mode commands

```
$31 / $53   Disk status (emulates a disk)
$31 / $52   Read sector (emulates a disk to load ModemLink)
$58 / $3B   ModemLink download
$58 / $3C   T: handler download
```

### Fake disk boot

The 1030 activates only on the **20th** status command — the OS
queries disks repeatedly and only after that many queries does
the 1030 "wake up" and respond, avoiding interfering with real
disks.

### Audio for tone dialling

Leaks via the SIO audio-in line through the TMS99532's EXI pin.
**Doesn't work on the 400** because the 400's SIO doesn't carry
the audio-in line.

### Pulse dialling ($4B command)

```
$x1-$xA  → 1-10 pulses
$xB      → ends the dial sequence
```

**ATASCII '0' ($30) won't dial 0** — the lower nybble is ignored
in the encoding, so $30 looks like "0 pulses" which the 1030
treats as "no operation".  Software must use $4A (= 10 pulses).

Hardware: 8050 @ 4.032 MHz + 4 K internal ROM + 256 B RAM + 8 K
external ROM.

CRC32: internal 329B1D5B, external 7ABDB8E7.

## SX212 modem

Hayes 1,200 baud, supports both SIO and RS-232.

- **NO on-board firmware** — software is provided by Sierra
  SC11008 + external program.
- Standard AT command set.
- **TIES (Time-Independent Escape Sequence) not supported.**
- Motor line = enable line (410/1010-style cassette wiring).
- Proceed = CD inverted.  Interrupt = HS inverted.
- 300/1200 auto-detect.

## R-Verter

RS-232 adapter with **no UART** — POKEY does framing and timing;
software handles parity and stop bits.  Motor line = enable.
CD → Proceed (inverted), DSR → Interrupt (inverted).

## Atari 410 / 1010 Program Recorder

The Atari cassette deck.

### Motor line

The motor line on the SIO bus serves double duty:

- Enables the motor (relay-controlled).
- **Acts as audio voltage source** for the cassette's amplifier.
  When motor is off, the audio output is muted.

### Playback (tape → POKEY)

Two bandpass filters at ~4 kHz and ~5 kHz, comparator → SIO data
line.  4 kHz = bit 0, 5 kHz = bit 1 (FSK).

### Record (POKEY → tape)

POKEY's two-tone mode with `AUDF1 = 5` and `AUDF2 = 7` from the
64 KHz clock → 5,327 Hz / 3,995 Hz tones.

### Byte format

```
1 start bit (low) + 8 data bits LSB-first + 1 stop bit (high)
```

### Turbo mods

Aftermarket turbo loaders bypass the FSK filters and use SIO
command-line modulation directly for higher bandwidth — typically
3,000-6,000 bits/sec instead of 600.

## MidiMate

MIDI 31,250 baud via an external 4 MHz crystal / 128 (POKEY
external clock via SKCTL).  Sync input → SIO interrupt → PIA
CB1.  Motor line = enable.

## Pocket Modem (BOT Engineering)

300 baud.  POKEY full-duplex at 110 / 210 / 300 / 500 baud
configurations.  Command line = data.  Motor = clock (falling
edge shifts a bit in).

### 4 mode bits

```
D0  Command enable
D1  Off-hook
D2  Origin (1) / Answer (0)
D3  Dial enable
```

Shift rate ~1 bit per 6 video frames (so ~10 Hz at full speed).
Pulse dial via command-line on/off-hook pulsing.

Carrier → Proceed line.  Ring → Interrupt (count pulses;
software switches to mode %1010 to enter dial-detect state).

## Corvus Disk System

External hard drive via joystick ports 3 + 4 (uses both
simultaneously) on Atari 400 / 800.  **Will not work on
XL/XE** because those models have only 2 joystick ports.

### Protocol

Half-duplex 4-bit "nibble bus".  PORTB bits 4-6 = command,
bit 7 = strobe (falling edge clocks):

```
000  Write low nibble
001  Write high nibble + send
010  Receive + read low nibble
011  Read high nibble
100  Status
```

Disk addressed as linear 512-byte blocks.  Sectors of 128 / 256
/ 512 / 1,024 bytes.

## ComputerEyes (Digital Vision)

A 320×192 bi-level video capture device that plugs into joystick
ports 1 + 2.

### Capture

- **One pixel per scanline** — extremely slow: 5.3 seconds for a
  single full frame.
- 16-level grayscale via multiple passes: 85 seconds total.
- Asynchronous HSYNC sense via 10-15 µs stretched pulses.

### Pin assignments

```
PORTA on joystick 1:
  D7  HSYNC
  D6  Video
  D5  Sweep enable

PORTA on joystick 2:
  D3:D0  Threshold (4-bit DAC controls bi-level threshold)
```

## See also

- [pia-sio.md](pia-sio.md) — SIO bus protocol.
- [pokey.md](pokey.md) — POKEY's pot-counter mechanism.
- [disk-drives.md](disk-drives.md) — disk-side details.
