# Disk drives

The Atari disk system is built on a high-level block protocol over
SIO, with WD-family FDC chips inside the drives.  This document
covers the protocol, on-disk formats, drive-specific quirks, and
the long catalogue of compatible third-party drives.

## Common baseline

Every Atari-compatible drive in the family descends from the 810's
90 KB format.  Common contract:

- **Logical sector range**: 1-720 in Single Density (max 65,535 =
  8 MB for protocol-extended drives).  Sector 0 is unused by
  convention.
- **High-level block protocol**: host requests sector N, drive
  returns 128 or 256 bytes.  The drive firmware handles the
  underlying FM/MFM encoding, track stepping, retries, etc.
- **All drives use a WD FDC chip** (1771 / 1772 / 179X / 279X
  family) except a few oddballs (Percom, Concorde) that use UARTs.

## Disk formats

| Format       | Capacity | Layout                    | Encoding |
|--------------|----------|---------------------------|----------|
| SD (Single)  | 90 KB    | 40 trk × 18 sect × 128 B  | FM       |
| ED (Medium)  | 130 KB   | 40 trk × 26 sect × 128 B  | MFM      |
| DD (Double)  | 180 KB   | 40 trk × 18 sect × 256 B  | MFM      |
| DSDD         | 360 KB   | 40 trk × 18 × 256 × 2 sd  | MFM      |
| 512-byte protocol | varies | 512 B sectors throughout | varies   |

**SD only**: the original 810 supports this and nothing else.

**DD boot sectors quirk**: track 0 sectors 1-3 are stored as 256-byte
physical sectors, but the SIO protocol still presents them as 128
bytes.  Firmware extends them on write (last 128 bytes usually
`$00`), discards the second half on read.  **Exception**: 1050
Duplicator has all-128-byte boot sectors.

**DSDD reverse-side mapping** (XF551): side 0 follows the usual
forward mapping (SIO sector 1 = track 0 side 0 sector 1).  Side 1
is **reversed in track order** (SIO sector 721 = track 39 side 1
sector 18; SIO sector 1440 = track 0 side 1 sector 1).  This
matters for accurate emulation but is invisible at the SIO level.

## Rotation rates

```
288 RPM   810, 1050, most others
300 RPM   XF551, Percom RFD-40S1, Amdek, ATR8000 5.25" mode
360 RPM   ATR8000 in 8" mode
```

## Status command ($53) details

Returns a 4-byte block.  See [pia-sio.md](pia-sio.md) for byte 0;
the rest:

```
Byte 1  Inverted FDC status (bit clear = error):
        B7  Not ready
        B6  Write-protect detect
        B5  Deleted sector
        B4  Record not found
        B3  CRC error
        B2  Lost data
        B1  Data request pending
        B0  Busy
Byte 2  Operation timeout in 64-frame multiples.
        $E0 = 4 minutes NTSC; $20 = 34 seconds.
        **Don't return < $E0 in disk emulators!**
        Real-drive format operations need ~4 minutes; SIO2PC
        emulators that return $03 break legitimate use.
Byte 3  Usually $00.
```

The "inverted" thing is real: bit clear = error.  Bit 7 set means
"ready", bit 7 clear means "not ready".

## Standard commands

```
$21  Format SD/DD                     (use AUX = $00)
$22  Format medium (ED)               (only way to set ED)
$3F  Get high-speed index             (returns POKEY divisor byte)
$4E  Read Percom block                (12 bytes, big-endian)
$4F  Write Percom block
$50  Put sector                       (no verify)
$52  Read sector
$53  Status
$57  Write sector with verify         (+208 ms vs $50)
$66  Format skewed                    (US Doubler, Tygrys)
$A1  Format with high-speed skew      (Indus GT)
$A2  same                             (XF551)
$A3  same                             (variant)
$CE  Read Percom high-speed           (XF551, Indus GT)
$CF  Write Percom high-speed
$D0  High-speed put                   (XF551, Indus GT)
$D2  High-speed read
$D3  High-speed status
$D7  High-speed write
```

**XF551 rev 7.7 bug**: $21 Format with AUX1=$10 / AUX2=$50 produces
an infinite format loop.  Use AUX=$00 always.

## Percom block

12 bytes describing a drive's physical geometry.  **Big-endian** —
Percom was a 6809-based company and used the Motorola byte order.

```
+0  Tracks (e.g. 40)
+1  Step rate (FDC-specific)
+2  Sectors per track MSB
+3  Sectors per track LSB
+4  Sides minus 1 (0 = single-sided)
+5  Density:  0 = 5.25" FM
              2 = 8" FM
              4 = 5.25" MFM
              6 = 8" MFM
+6  Sector size MSB
+7  Sector size LSB
+8  Drive present flag
+9  Unused
+10 Unused
+11 Unused
```

Density bit 1 set indicates 8" disk with clock-doubling on Percom
RFD-40S1 and ATR8000.

**US Doubler / Super Archiver bug**: these drives do not update
the Percom block when a new disk is inserted.  Software must
explicitly re-read the Percom block after any disk-change event.

## High-speed protocols

| POKEY div | Baud (NTSC) | Use                                  |
|-----------|-------------|--------------------------------------|
| $28 (40)  | 19,040      | Standard SIO                         |
| $10 (16)  | 38,908      | XF551, Indus Synchromesh, Happy 1050 |
| $0A (10)  | 52,640      | US Doubler, Tygrys 1050              |
| $09 (9)   | 55,930      | Speedy 1050                          |
| $06 (6)   | 68,837      | Indus SuperSynchromesh, 1050 Turbo   |
| $00 (0)   | 127,840     | Fastest internal, needs special HW   |

Transmit / receive must agree within ±5% for stop-bit alignment to
work.  At these speeds, the standard 1.5 ms gap between command
and data frames is squeezed but still functional.

## Drive characteristics

Selected drives with their distinguishing specs:

| Drive            | CPU           | ROM | RAM  | Densities    | RPM | HS    | Buffer |
|------------------|---------------|-----|------|--------------|-----|-------|--------|
| 810 rev B/C/E    | 0.5MHz 6507   | 2K  | 0.25K | SD only      | 288 | —     | —      |
| Happy 810 rev 7  | 0.5MHz 6507   | 6K  | 3.25K | SD           | 288 | 38K   | R/W    |
| 810 Turbo        | 1MHz 6507     | —   | 4.25K | SD + DD      | 288 | —     | —      |
| 815              | 2MHz 6507     | 4K  | —    | DD only      | 288 | —     | —      |
| 1050 (base)      | 1MHz 6507     | 4K  | 0.25K | SD + ED      | 288 | —     | —      |
| Happy 1050       | 1MHz 6507     | 8K  | 6.25K | SD + ED      | 288 | 38/52K| R/W    |
| Super Archiver   | 1MHz 6507     | 4K  | 2.25K | SD + ED      | 288 | —     | —      |
| Speedy 1050      | 65C02         | 16K | 8.25K | SD + ED      | 288 | 55K   | R/W    |
| US Doubler       | 1MHz 6507     | 4K  | 0.375K | SD + ED     | 288 | 52K   | —      |
| 1050 Duplicator  | —             | 8K  | 8.25K | SD + ED      | 288 | 52K   | R only |
| 1050 Turbo       | 1MHz 6507     | 8K  | 0.25K | SD + ED      | 288 | **71K**| —      |
| TOMS 1050        | 1MHz 6507     | 8K  | 8.25K | SD + ED      | 288 | varies| R/W    |
| I.S. Plate       | 1MHz 6507     | 4K  | 16.25K!| SD + ED     | 288 | 52K   | R/W    |
| XF551            | 8.3MHz 8040   | 4K  | 0.25K | SD/ED/DD/DSDD| 300 | 38K   | —      |
| Indus GT         | 4MHz Z80      | 4K  | 2-64K!| SD/ED/DD     | 288 | 38/68K| R/W    |
| ATR8000          | 4MHz Z80      | 4K  | 16-64K| SD/DD/DSDD+ | 300/360 | — | varies |
| Percom RFD-40S1  | 1MHz 6809     | 2K  | 1K   | SD/DD/DSDD+ | 300 | —     | —      |
| Concorde C-221M  | 7.3MHz Z8681  | 2K  | 1K   | SD only      | —   | —     | —      |

**Speedy 1050** and **Indus GT** are the high-end choices — large
RAM, fast CPU, full read/write buffering.

## Bit-banging vs UART

Most drives **bit-bang** the SIO serial protocol — their firmware
contains tight timing loops that toggle the SIO line at 19,040 Hz.
This is why they target 18,866-19,040 baud (the SIO's POKEY
divisor $28).

Exceptions: **Percom RFD-40S1** and **Concorde C-221M** use a
hardware UART instead of bit-banging.

## Read tone

POKEY's async receive toggles its audio output once for every
incoming bit transition.  At 19,040 baud you get ~19 toggles per
byte → an audible tone at about half the byte rate:

- **810**: 943.4 Hz "warble" during reads.
- **1050**: 910.8 Hz.

This is the characteristic "drive talks" sound and is purely
audio leakage; no software relies on it.

## Step timings

```
810           5.3 ms per full track
815           5.2 ms per full track
1050         10.2 ms per HALF track (= 20 ms/full!) — the
              characteristic "grr-grr" sound
Speedy 1050   4.3 ms per half track
Indus GT      9.9 ms per full track
```

The 1050's half-track step pattern is unique — it lets the drive
exploit double-step formats for copy protection.

## Format strategies

- **Forward format, backward verify**: most drives.
- **Per-track format + verify**: alternative for safety.
- **Index method**: XF551 and ATR8000 sync formatting to the
  disk's index pulse, eliminating per-track skew variation but
  taking longer.

Fill bytes between sectors:

```
Most drives  $00
XF551        $B6
1050 Turbo DD $BF
ATR8000      $92 or $49
Amdek        $49
```

## Interleaving

Standard interleaves:

- **SD: 9:1** (sectors in order 1, 10, 2, 11, 3, 12, ...).  2 full
  rotations to read all 18 sectors.
- **ED: 13:1**.
- **DD: 15-17:1** (longer transfer time per sector).
- **Indus GT high-speed**: 6:1 / 5:1 / 4:1 depending on baud.

## FDC chip family

| Chip    | Encoding   | Density | Used in        |
|---------|-----------|---------|----------------|
| WD1771  | FM only   | SD      | 810            |
| WD1770  | FM + MFM  | SD/DD   | various        |
| WD1772  | FM + MFM (8 MHz) | SD/DD/ED | XF551 |
| WD1793  | FM + MFM  | SD/DD   | 1050 (some)    |
| WD2793  | FM + MFM  | SD/DD/ED| 1050 rev K/L   |
| WD1797  | external side select | varies | (various)  |
| WD2797  | side compare | varies | (various)    |

**179X/279X vs 1797/2797 incompatibility**: even on single-sided
disks!  179X uses command bits 1+3 for side compare; 1797 uses
external side-select pin.  The 1050 rev L workaround: use FDC
command $88 to disable 2793 side-compare for 2797 compatibility.

### Capture range (1050)

```
83% to 127% nominal FM bit period
86% to 122% nominal MFM bit period
```

Accommodates ±5% spindle speed variation.

### RNF timeout

```
WD1771           2 revolutions before reporting Record Not Found
All others       5 revolutions
```

### Head load delays

```
1771 @ 1 MHz     20 ms      (810)
279X @ 1 MHz     30 ms      (1050)
1772 @ 8.3 MHz   14.4 ms    (XF551)
```

810 and 1050 firmware overrides the FDC's built-in step rates;
XF551 uses them directly.

## Write Track / Read Track commands

These low-level commands let the host do full-track operations:

- **Write Track**: waits for index pulse deassert → reassert
  before writing.  The data stream includes `$F7` tokens that mean
  "compute and write 2-byte CRC-16" — the FDC computes the CRC
  over the previous bytes and emits 2 raw bytes.  Each `$F7` also
  doubles the next DRQ delay.
- **Read Track**: returns only the data bits, **not** the clock
  bits.  This means the CPU cannot distinguish a sync `$FE` (with
  special clock pattern) from a normal data `$FE`.  Recovery
  requires re-correlating against expected sync patterns.

## Anomalies — FDC status codes

The same physical condition produces different FDC status codes
on different drives.  Selected critical anomalies:

| Condition          | 810      | 1050    | XF551   | 815     |
|--------------------|----------|---------|---------|---------|
| Normal             | $FF (Cmpl) | $FF (Cmpl) | $FF (Cmpl) | $00 (Cmpl) |
| Write protect      | $BF      | $BF     | $BF     | last    |
| Record not found   | $EF      | $FF     | $FF     | $10/$18 |
| Data CRC / weak    | $F7      | $F7     | $F7     | $08     |
| Address CRC        | $E7      | $FF     | $FF     | $10/$18 |
| Deleted sector     | $9F      | $DF     | $DF     | $00     |
| Long sector        | $FC/$FE  | $F9     | $F9     | $10/$18 |

### Key quirks

- **810 FDC bus is inverted** — status bits inverted in the raw
  FDC pin reading.  Firmware un-inverts before returning to host.
  Internal debugging on an 810 board sees inverted bits.
- **XF551 RNF/address-CRC**: returns type-I status ($FF/$BF)
  instead of $EF/$E7.  Software that relies on the 810's $EF/$E7
  codes to detect copy protection won't see them on an XF551.
- **Long sector (>128 B on 810)**: the 810 stops on FDC interrupt
  but reads status while the FDC is still reading data.  Neither
  Lost Data nor CRC bit asserts.  Status is $FE/$FC.  First 128
  bytes are returned to the host with Error.  Indus GT and Percom
  RFD-40S1 use physical sector size, so they don't trigger this.
- **Weak sector**: weakly recorded → random read → guaranteed CRC
  error.  Used for copy protection.
- **Phantom sectors**: multiple sectors with the same logical ID
  on the same track.  Rotational timing determines which one is
  returned to the host.  Firmware retries (up to 2× on error) can
  mask phantom-sector detection.
- **No disk in drive**: behaviour varies wildly.  810 turns motor
  on, retries, then returns Error+RNF.  1050 rev H/J turns motor
  on and returns Error+NotReady without seeking.  1050 rev K/L
  doesn't turn motor on.  US Doubler returns NAK without motor.
  1050 Turbo always boots its built-in copy software from the
  controller ROM.

## Track buffering effects

Drives with track buffers (Happy 1050, Indus GT, Speedy 1050)
read entire tracks into RAM, then serve sector requests from the
buffer.  This gives ~25% speedup at normal speed, but **breaks
many copy-protected disks** that rely on rotational timing or
weak sectors — the cached read always returns the same bytes,
losing the protection mechanism.

For SD, a minimum 2.25 KB buffer suffices.

**Write buffering** is dangerous: if the user changes the disk
between a buffered write and the actual flush, the buffer goes
to the new disk and corrupts it.  Most drives disable write
buffering by default.

## Disk-change detection

```
1050              FDC "Not Ready" toggled by drive-lever switch
810               Write-protect sensor toggle on insert/remove
```

Both can fail during active reads (a careless eject + insert
during read produces stale cache or write-to-wrong-disk).

## Double-sided mapping

```
ATR8000   Side 1 mapped FORWARD: track 39 side 0 sec 17 →
          track 0 side 1 sec 0, continuing in the same direction.
XF551     Side 1 mapped REVERSE + reversed interleave (as noted
          above).
```

## 6532 RIOT (used in 810)

The 810 controller has a 6532 RIOT chip in addition to the FDC.
Interval timer registers at `$4`-`$7` / `$C`-`$F` start countdown
sequences.  Address bits A1-A0 select the prescaler:

```
A1:A0 = 00  divide by 1
A1:A0 = 01  divide by 8
A1:A0 = 10  divide by 64
A1:A0 = 11  divide by 1024
```

Total delay = `N × prescaler + 1` cycles.  Underflow generates an
IRQ if A3 bit was set when starting the timer.  After underflow,
the timer continues at 1T rate.

Reading `$4` or `$C` clears the IRQ flag and resets the timer to
the originally-loaded interval.

The 810 firmware uses the RIOT for "fake index pulse" generation
(many tracks don't have reliable index timing from the drive
mechanism — the firmware uses the RIOT to time the rotation
internally).

## Ideal SD read timing (810)

A back-to-back read of two sectors takes about 90.16 ms minimum
(155.8° rotation per second):

```
Command sent              2.63 ms
Drive ACK                 0.59 ms
Command-to-FDC overhead   3.22 ms
Rotational delay          0-208 ms
Sector data read          9.66 ms
Checksum + return         74.06 ms
```

Reading two consecutive sectors back-to-back requires they be on
**opposite ends of the track** (the rotational delay would
otherwise be ~200 ms for adjacent sectors at SD interleave).

## Atari OS interaction

The OS exposes the SIO interface through a Device Control Block
(DCB) at `$0300`-`$030B`.  See [pia-sio.md](pia-sio.md) for the
full DCB layout.  Disk-relevant fields:

```
$0300  DDEVIC   $31-$3F for D1: through D15:
$0301  DUNIT    Unit number override
$0302  DCMND    Command (e.g. $52 read, $50 put)
$0303  DSTATS   Return status
$0304  DBUFLO   Buffer pointer low
$0305  DBUFHI   Buffer pointer high
$0306  DTIMLO   Timeout (from Status byte 2)
$0308  DBYTLO   Byte count low (typically $80 for SD sector)
$0309  DBYTHI   Byte count high
$030A  DAUX1    Sector number low
$030B  DAUX2    Sector number high
```

To read sector 1 of D1:

```
    lda #$31
    sta $0300
    lda #$01
    sta $0301
    lda #$52        ; Read
    sta $0302
    lda #<buffer
    sta $0304
    lda #>buffer
    sta $0305
    lda #$80
    sta $0308
    lda #$00
    sta $0309
    lda #$01
    sta $030A       ; sector 1
    lda #$00
    sta $030B
    jsr $E459       ; SIOV
```

## See also

- [pia-sio.md](pia-sio.md) — SIO protocol, command frames.
- [pokey.md](pokey.md) — serial port and timing.
- [accessories.md](accessories.md) — non-disk peripherals.
