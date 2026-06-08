# PIA 6520 and the SIO bus

The PIA (Peripheral Interface Adapter) is a stock Motorola 6520
chip used by Atari for two purposes:

1. **Joystick I/O**: Port A reads sticks 1 and 2 (XL/XE) or sticks
   1-2 + 3-4 (800).  Port B reads sticks 3-4 on 800.
2. **MMU on XL/XE**: Port B doubles as the memory-management
   register that switches OS ROM, BASIC, and extended-memory
   banking.

The PIA also provides 4 control lines (CA1, CA2, CB1, CB2) that
Atari wired to the SIO bus for cassette motor control and
serial-bus handshaking.

## Registers ($D300-$D303, mirrored 64×)

```
$D300  PORTA / DDRA   joysticks 1+2 on XL/XE
                      (multiplexed with DDR via PACTL bit 2)
$D301  PORTB / DDRB   joysticks 3+4 on 800 / MMU on XL/XE
                      (multiplexed via PBCTL bit 2)
$D302  PACTL          port-A control register
$D303  PBCTL          port-B control register
```

The PIA decodes only the low 2 bits of its address, so the entire
register set is **mirrored 64 times** across `$D300`-`$D3FF`.
References like `$D3F2` (= PACTL) are common.

### PACTL / PBCTL layout

PACTL and PBCTL have identical bit layouts (PACTL controls CA1/CA2
and PORTA's DDR mode; PBCTL controls CB1/CB2 and PORTB's DDR mode):

```
D7    IRQA1 status (read-only).  1 if CA1/CB1 IRQ pending.
D6    IRQA2 status (read-only).  1 if CA2/CB2 IRQ pending.
D5:D3 CA2/CB2 I/O mode:
        000 input, IRQ on negative edge
        001 input, IRQ on positive edge
        010 input, no IRQ on negative edge
        011 input, no IRQ on positive edge
        100 output, asserts low on PORTA/B read (or write for B)
        101 output, pulses low one cycle on PORTA/B access
        110 output, asserts low (continuous)
        111 output, negates (continuous high)
D2    Direction-register access enable:
        0  PORTA/B address → DDR
        1  PORTA/B address → data register
D1    CA1/CB1 edge mode:
        0  IRQ on negative edge
        1  IRQ on positive edge
D0    CA1/CB1 IRQ enable
```

### Direction switching

PORTA and PORTB are accessed via the **same address** as DDRA and
DDRB, distinguished by PACTL/PBCTL bit 2.  Typical initialisation:

```
ldx #$38              ; PACTL bit 2 = 0 → next read/write hits DDR
stx pactl
sta porta             ; write to DDR (here, A=0 makes all bits
                      ; inputs)
ldx #$3C              ; PACTL bit 2 = 1 → restore to data mode
stx pactl
```

This is the canonical Atari "joystick port = inputs" setup.

### Joystick reading

Each joystick port presents 4 direction bits (active-low) and a
trigger bit (read separately via GTIA TRIG0-3):

```
PORTA on XL/XE  PORTB on 800
D7  J2 right    J4 right
D6  J2 left     J4 left
D5  J2 down     J4 down
D4  J2 up       J4 up
D3  J1 right    J3 right
D2  J1 left     J3 left
D1  J1 down     J3 down
D0  J1 up       J3 up
```

**Active-low**: a bit reads 0 when the corresponding direction is
held.  An idle joystick (no directions pressed) reads `$FF`.

There are **no diodes** in the CX-40 joystick, so pressing
opposing directions simultaneously can register both — code that
checks "up XOR down" must be aware of this.

### XL/XE PIA Port B as MMU

On XL/XE machines, PORTB is repurposed as a memory-management
register.  See [system-architecture.md](system-architecture.md)
"PIA Port B banking" for the bit-by-bit layout.

In short: the bits act as **enable controls** for OS ROM, BASIC
ROM, extended memory banks, and the self-test ROM.  Joystick 3-4
input on these models is therefore impossible without external
hardware.

## SIO bus

Atari wired four PIA control lines to the SIO bus for handshaking:

| Line | PIA pin   | Direction       | SIO function                       |
|------|-----------|-----------------|------------------------------------|
| CA1  | input     | peripheral → CPU | SIO PROCEED (used by 1030 modem)  |
| CA2  | output    | CPU → peripheral | SIO MOTOR (cassette motor control) |
| CB1  | input     | peripheral → CPU | SIO INTERRUPT (used by 1030 modem) |
| CB2  | output    | CPU → peripheral | SIO COMMAND (active low)           |

The CB2 (COMMAND) line drops to ground during the command-frame
phase of an SIO transaction, signalling all peripherals that the
next 5 bytes on DATA OUT are a command (rather than payload data).

### CA2 / CB2 output control

To assert COMMAND low (for the duration of a command frame):

```
lda pbctl
and #$C7              ; clear bits 3-5
ora #$30              ; set bits 4-5 → mode %110 = assert low
sta pbctl
```

To release:

```
lda pbctl
and #$C7
ora #$38              ; mode %111 = assert high
sta pbctl
```

Similarly for CA2 (cassette motor).  The OS does this through
SIOMTR routines in the kernel.

## SIO protocol

The SIO bus carries up to 16 peripherals (each with a unique device
ID) over a daisy-chained 13-pin connector.  Two data lines:

- **DATA OUT**: computer → peripheral.
- **DATA IN**: peripheral → computer.

Each line is independent — full-duplex is theoretically possible
(and exploited by the 1030 modem) at different rates.

POKEY's serial port handles all bytes.  Standard format:

- 1 start bit + 8 data bits LSB-first + 1 stop bit.
- No parity.
- Default 19,200 baud (POKEY divisor `$28`).

### Command frame (5 bytes)

```
Byte 1  Device ID
Byte 2  Command code
Byte 3  Aux 1
Byte 4  Aux 2
Byte 5  Checksum
```

**Checksum**: 8-bit with carry wrap-around.

```
chksum = 0
for byte in [device, command, aux1, aux2]:
    chksum = chksum + byte
    if chksum > 255:
        chksum = (chksum & 0xFF) + 1
```

In 6502:

```
    clc
    lda #0
    adc device
    adc command
    adc aux1
    adc aux2
    adc #0          ; fold carry back in
    sta checksum
```

### Standard device IDs

```
$31-$3F  Disk drives (D1: through D15:)
$40      Generic printer (P:)
$41      820 40-col, 850 P2:
$42      1025 80-col (P3:)
$45      1029 / APE (P6:)
$46      AspeQt
$4F      Poll address for Type 3/4 polls
$50-$53  850 serial ports (R1:-R4:)
$58      1030 modem (T:)
$5F      Cassette (C:) — virtual, intercepted by OS, never on bus
$6F      PCLink / DOS2DOS
$70-$74  SIO2USB / SDrive variants
$72      SIO2SD
≥$80     Inaccessible to 65C816 XL OS
```

### Command protocol

```
Phase 1  COMMAND line drops, computer sends 5-byte frame
         waiting 750 µs to 1.6 ms before, 650-950 µs after.
Phase 2  Peripheral responds ACK ($41) or NAK ($4E) within 16 ms.
Phase 3  (Write commands)  Computer sends data frame
                          (sector data + checksum).
Phase 4  Peripheral executes command (can take milliseconds to
         minutes for format commands).
Phase 5  Peripheral sends Complete ($43) or Error ($45) byte
         after ≥250 µs delay.
Phase 6  (Read commands)  Peripheral sends data frame
                         immediately after C/E byte — no delay,
                         so receiver must keep POKEY in RX mode.
Phase 7  End.
```

### ACK / NAK / Error rules

- **NAK** is sent **only** for:
  - Bad command-frame argument bits (peripheral-specific).
  - Bad data-frame checksum (write commands).
- **NEVER NAK** for unsupported device ID (silent ignore — multiple
  devices share the bus, the addressed one responds, others stay
  quiet).
- **NEVER NAK** for command-frame checksum error (silent ignore —
  the bus is noisy enough that bad checksums happen, retry).
- NAK is valid only during the command-frame ACK phase or
  data-ack phase, within 16 ms.
- Execution failures use **Error** ($45) in phase 5, not NAK.

### Status command ($53)

Universal command — every SIO peripheral responds to it.  Returns
a 4-byte block:

```
Byte 0  Device status (bit-encoded):
          D0  Last command frame errored
          D1  Last data frame errored
          D2  Last "put" command failed
          D3  Write-protect-related failure
          D4  Motor running (drives)
          D5  Double density
          D6  Double-sided
          D7  Enhanced density
Byte 1  Device-specific
        Disk: inverted FDC status (bit clear = error)
        820 printer: AUX1 mode last set
Byte 2  Operation timeout in 64-frame multiples.  $20 = 34s,
        $E0 = 4 min NTSC.  Don't return < $E0 on disk emulators!
        (Real drives need long format timeouts.)
Byte 3  Usually unused.
```

The inverted FDC status byte 1 is a notorious source of bugs.
Bit layout (high bit clear = condition):

```
B7  Not ready
B6  Write-protect detect
B5  Deleted sector
B4  Record not found
B3  CRC error
B2  Lost data
B1  Data request pending
B0  Busy
```

### Polls

The SIO protocol has several "poll" commands to discover devices:

- **Type 0 poll**: disk boot — reads sector 1 from D1:.  Sent at
  power-up; disk drives respond.  850 and 1030 also respond
  (they emulate disk boot to load their handler tables).
- **Type 1 poll** (`$3F` at device `$4F`): boot loader — returns a
  12-byte DCB that loads a handler at `$0500` and JSRs to `$0506`.
  AUTORUN.SYS hardcodes `$0506`.
- **Type 3 poll** (`$40` at device `$4F`): polls all responding
  devices at once.  Each device responds on a different retry
  count (up to 28 attempts).  Returns a 4-byte (handler size lo,
  handler size hi, device ID, version) — then the host downloads
  the handler via `$26` (download).  **Command $40 is globally
  reserved across all device IDs.**
- **Type 4 poll**: like Type 3 but AUX1 = device name byte (ATASCII
  letter, e.g. `H`) + unit (e.g. `$01`).  Triggered when CIO
  encounters an unknown device.
- **Null poll** (`$4E`/`$4E` aux bytes): resets all retry counters.

### Handler download / relocation

When a host downloads a handler from a polled device, the bytes
include relocation records.  Format:

```
$00  Text (non-zero-page section)
$01  Text (zero-page section)
$02-$09  Relocation references — 8 combinations of:
         - reference section (text vs zp)
         - target section
         - reference width (byte / word / lo-byte / hi-byte)
$0A  Non-relocatable text (literal copy)
$0B  End record (1-byte self-start type + 16-bit start address)
```

`$08`/`$09` (hi-byte references) support relocation anywhere, not
just page-aligned destinations.

## Disk-specific commands

See [disk-drives.md](disk-drives.md) for full disk drive coverage.
Brief command summary:

```
$21  Format
$22  Format medium (ED only)
$3F  Get high-speed index (returns POKEY divisor)
$4E  Read Percom block (12 bytes, big-endian)
$4F  Write Percom block
$50  Put sector (no verify)
$52  Read sector
$53  Status
$57  Write sector (with verify, +208 ms)
$66  Format skewed (US Doubler / Tygrys)
$A1/$A2/$A3  Format with high-speed skew
$CE/$CF  Read/Write Percom high-speed
$D0/$D2/$D3/$D7  High-speed put/read/status/write
```

## Cassette via SIO

**Cassette (`$5F`) is virtual** — the OS intercepts cassette
operations at the CIO level and drives the FSK directly through
POKEY's two-tone mode.  Cassette bytes never appear on the SIO
data lines.

The motor line **is** real, though — CA2 from the PIA controls
the cassette motor relay.  The OS asserts CA2 low for motor-on,
high for motor-off.

## OS Device Control Block

The OS communicates with SIO peripherals via a DCB (Device Control
Block) at `$0300`-`$030B`:

```
$0300  DDEVIC   Device ID
$0301  DUNIT    Unit number (drive number 1-15, etc.)
$0302  DCMND    Command code
$0303  DSTATS   Return status
$0304  DBUFLO   Data buffer low
$0305  DBUFHI   Data buffer high
$0306  DTIMLO   Timeout low (64ths of a second)
$0307  DUNUSE   Unused
$0308  DBYTLO   Byte count low
$0309  DBYTHI   Byte count high
$030A  DAUX1    Auxiliary 1
$030B  DAUX2    Auxiliary 2
```

To make an SIO call:

```
    ldx #$0B
fill_dcb:
    lda mydcb,x
    sta $0300,x
    dex
    bpl fill_dcb
    jsr $E459       ; SIOV — SIO entry point
    lda $0303       ; check DSTATS for return
```

## See also

- [pokey.md](pokey.md) — the serial port hardware.
- [disk-drives.md](disk-drives.md) — full drive details, formats,
  anomalies.
- [accessories.md](accessories.md) — non-disk peripherals (modems,
  printers, cassette).
