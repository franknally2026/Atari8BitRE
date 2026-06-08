# Parallel Bus Interface (PBI)

PBI is the Atari XL/XE expansion bus.  Introduced with the 1200XL,
it exposes the full address bus + control signals to a 50-pin
edge connector, allowing peripherals to map themselves into the
machine's address space.  On XE machines the equivalent is the
**Enhanced Cartridge Interface (ECI)**, which combines with the
cartridge port to give similar capabilities.

Adapters convert PBI ↔ ECI in either direction.

## Address map

PBI devices live in three reserved address ranges:

```
$D1xx     Device-specific I/O (16 KB visible to multiple devices)
$D6xx     Device-specific I/O
$D7xx     Device-specific I/O
$D1FF     Shared control register (PDVS write / PDVI read)
$D800-$DFFF  PBI firmware window (overlays math pack)
```

When no PBI device is active, reads from these ranges return
**undriven bus data** (floats high or whatever the bus picks up).
This is similar to the floating-bus behaviour described in
[cartridges.md](cartridges.md).

## PDVS — Device Select ($D1FF write)

```
D7  Device 7
D6  Device 6
...
D0  Device 0
```

**One bit per device.**  Set exactly one bit to select that
device.  Writing `$00` deselects all.

The PDVS register is *not* decoded by the computer — each PBI
device must implement the selection logic in its own firmware,
watching writes to `$D1FF` and activating when its bit goes
high.

Typically a device responds to its select bit by mapping its
firmware ROM into `$D800`-`$DFFF`.  The OS Math Pack normally
lives there; PBI devices that overlay are mutually exclusive
with floating-point operations until deselected.

**Black Box** is an exception: it only partially decodes
`$D1FF` for device selection.

## PDVI — Device IRQ Status ($D1FF read)

```
D7  Device 7 IRQ pending
D6  Device 6 IRQ pending
...
D0  Device 0 IRQ pending
```

Each bit indicates an IRQ pending from the corresponding device.
Acknowledgement is device-specific.  The IRQ chain feeds back into
VPIRQ ($0238) on XL/XE OS.

## Math Pack overlay

The OS Math Pack at `$D800`-`$DFFF` is arbitrable via the **CASINH
(CAS Inhibit)** signal, sometimes called **EXTENB** in PBI docs.
When a PBI device asserts CASINH, the OS sees no math pack at
`$D800`-`$DFFF` — instead, the device's firmware appears there.

**Caveat**: on 130XE, extended memory is controlled by CASINH.
This means PBI devices that assert CASINH can collide with ext-mem
banking.  Most well-behaved devices coordinate via PDVS to only
overlay when explicitly selected.

**Ultimate1MB** isolates its extended memory from CASINH
(it asserts CASINH for its own purposes) → U1MB ext mem is
excluded from PBI overlay mapping.

## ICD Multi I/O (MIO)

Adds SCSI + parallel printer + RS-232 to an XL/XE.  Memory map:

```
$D100-$D11F  Unused (potential future expansion)
$D1C0-$D1DF  6551 ACIA (RS-232 controller)
$D1E0-$D1FB  ACIA mirrors
$D1FC-$D1FF  MIO control registers
$D600-$D6FF  Banked 256-byte RAM window
```

### MIO control registers

```
$D1FC R/W:
  Read  → SCSI reset strobe (asserts reset, releases on next read)
  Write → RAM bank A8-A15 (write-only, 256-byte banks within
          local RAM)

$D1FD R/W:
  SCSI / printer data latch.
  **MIO convention: SCSI inverted (1 = 0 on bus),
                    printer non-inverted.**

$D1FE R: Status 1
  D7   REQ (SCSI request)
  D6   BUSY (SCSI busy)
  D5   BSY (0 = asserted)
  D2   I/O direction
  D1   MSG
  D0   C/D
  Reading also clears SCSI reset state.

$D1FE W: Control 1
  D7   BUSY IRQ enable
  D6   STROBE (printer)
  D5   RAM window enable
  D4   SEL (SCSI)
  D3:D0 RAM bank A16-A19

$D1FF R: Status 2 / IRQ
  D4   IRQ pending
  D3   Printer IRQ
  D2   DSR (RS-232)
  D1   CTS
  D0   DCD
  (Bits 3-4 are not latched — they reflect real-time state.)

$D1FF W: Control 2 / PBI select
  D5:D2  ROM bank (only one bit selects 2K bank from 8K firmware)
```

**SCSI hardware handshake**: any read or write to the data latch
auto-asserts ACK if REQ is currently asserted.  This makes
data transfer one instruction per byte.

## CSS Black Box

The original "do everything" PBI device — SCSI, parallel printer,
RS-232, screenshot capture, hardware menu.

```
$D120-$D13F  6551 ACIA (RS-232)
$D150-$D17F  6522 VIA
$D180-$D1BF  6821 PIA
$D1C0-$D1FF  Status / control
$D600-$D6FF  RAM bank window
```

### Control register

```
D7  DCD (RS-232)
D6  CTS
D5  DSR
D4  MSG (SCSI)
D3:D0  ROM bank (4 bits, 16 banks of 2K)
```

### Status register (PDVI-compatible)

```
D3  Menu button pressed
D2  Screenshot button pressed
D1  VIA IRQ pending
D0  ACIA IRQ pending
```

### 6522 VIA

Port A = SCSI / printer data.  **Black Box convention: SCSI
non-inverted, printer inverted** — the *opposite* of MIO!  Make
sure you know which device you're emulating.

Port B:
```
D0   I/O direction
D1   C/D
D2   SEL output
D3   RESET output
D4   BUSY input
D5   FAULT (DIP1 override input)
D6   BSY
D7   REQ
```

CA1 = REQ, CA2 = ACK (hardware handshake).  CB1 = button press
(negative-edge IRQ).  CB2 = printer STROBE (must be ≥0.5 µs low).

### 6821 PIA

**Wired CONVENTIONALLY** — not swapped like the main Atari PIA.
Register order is A / CA / B / CB instead of A / B / CA / CB.

Port A bits 0-5 (or 0-7 in 32K firmware mode) = 256B RAM bank.
PB0-PB1 = write-protect switches.  PB2-PB7 = DIP switches #2-7.
**For 32K firmware, PB2 doubles as the high ROM bank** → DIP #2
must be off.

CA2 = RS-232 RTS, CB2 = DTR.  CA1 / CB1 not connected.

### ROM banking

- **16K ROM**: 8 × 2K banks at `$D800`.  Banks 1, 2, 4, and 8
  must contain OS-PBI entry points (1 + 2 service IRQs).
- **32K ROM**: 7 banks selectable via PB2.  Bank 8 is inaccessible
  in 32K mode.
- **Bank 0**: disables the cartridge entirely.

### RS-232

The 6551 ACIA runs from a 1.8432 MHz crystal.  **÷16 external
clock is inoperative** in the Black Box wiring.  No control lines
are wired to the ACIA — hardware handshake is impossible.  DSR /
CTS / DCD come through STATUS bits 5-7; RTS / DTR through PIA
CA2 / CB2.

## Atari 1090 80-Column Video Card

Unreleased prototype.  Adds 80-column text display via a separate
CRTC chip (independent of ANTIC).

```
68B45 CRTC
2 KB SRAM video RAM
2 KB character ROM   (CRC32 829F5706)
2 KB firmware ROM    (CRC32 D2777837)
```

### Registers

```
$D1FA W   CRTC register address
$D1FB R/W CRTC register data
$D1FC W   VRAM aperture base low
$D1FD W   VRAM aperture base high
```

### Display

- 80×25 text, 8×8 cells.
- 14.318 MHz dot clock (NOT synced with ANTIC).
- 262 lines, 15.7 KHz H, 59.92 Hz V.
- **Monochrome** — no colour output.
- Cursor inverts the cell; characters with bit 7 set also invert.
  When both happen, the XOR gives no inversion.
- **HW cursor is not used** by the firmware (it's set up but
  bypassed in software for compatibility reasons).

### VRAM aperture (write-through)

`$D1FC` and `$D1FD` bits 3-7 set a 2 KB aperture base.  Writes
within the 2 KB window are **mirrored to both main RAM and video
RAM** — the host writes once and both copies update.  Reads come
only from main RAM (the bus snoops writes, not the MMU).

The aperture can be placed over I/O / ROM regions because it's
implemented as a bus snoop, not a memory map.  The aperture base
is **random on startup** — but this is OK because the firmware
relies on reads coming from main RAM, not video RAM.

### Other quirks

- **PBI device 0** ($01).  Math pack overlay happens when device
  is selected.
- **VRAM aperture is ALWAYS active**, even when device is
  deselected.
- **No IRQ** — hardware pulls up D0 of `$D1FF` read so the host
  thinks there's never an IRQ pending.
- Hardcoded to use the XL/XE OS Display Handler.

## Atari 1400XL / 1450XLD

The 1400XL was a modified 1200XL prototype that added:

- **V:** (voice) — Votrax SC-01 speech synthesizer.
- **T:** (modem) — 6551 ACIA + 74HC942 modem at 300 baud.

The 1450XLD added a **PDD (parallel disk drive)** as well.

### 1400XL PBI RAM

512 bytes of RAM at `$D600`-`$D7FF` dedicated to PBI device
firmware.  This is mapped by the MMU from memory normally hidden
by I/O space.

The handler uses `$D6xx` for V/T/PDD operations at addresses that
don't match the PBI slot numbers (an unusual decoding).  `$D7xx`
is unused.  Standard PDVI at `$D1FF`.

### 1400XL V: device (PBI 7, $80)

Votrax SC-01 speech synth:

```
$D100-$D103 W  Control latch
  D7    IRQ enable
  D5:D0 Phoneme code

$D104-$D107 W  Strobe
                Sends the latched phoneme to the SC-01.
```

The SC-01's A/R̄ signal goes through to PDVI bit 7 (irrespective
of D7 of the control latch) → polling possible without IRQ.

### 1400XL T: device (PBI 1, $02)

6551 ACIA + modem at 300 baud:

```
$D108-$D10B W  Control
  D7  ATTN to disk controller (borrowed signal)
  D6  Modem analog loopback
  D5  Phone audio enable
  D4  Phone off-hook
  D3  Connect internal audio to modem aux mix (for DTMF —
       includes POKEY, PBI, SIO, speech; **NOT GTIA**)
  D2  Shut off direct audio path (used with D3)
  D1  Originate (1) / Answer (0)
  D0  Squelch modem transmitter

$D10C-$D10F   ACIA registers
```

Pulse dial: toggle off-hook.  Tone dial: route internal audio
through the modem.

ACIA IRQ → PDVI bit 1.
/DCD ← carrier, /DSR ← ring, /CTS hardwired asserted.
/RTS, /DTR not connected.

### 1450XLD PDD (PBI 0, $01)

A DD-capable disk drive.  See [disk-drives.md](disk-drives.md) for
the drive details.

## See also

- [internal-devices.md](internal-devices.md) — Ultimate1MB's PBI
  device emulation feature uses the same bus protocol.
- [cartridges.md](cartridges.md) — SIDE 1/2/3 cartridges that
  also live in the `$D5xx` space.
