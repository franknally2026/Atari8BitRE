# Cartridge port and cartridge types

The Atari cartridge port is a memory-mapped expansion slot: when a
cart is inserted, ROM (or RAM, or both) appears in the CPU's
address space.  Beyond simple ROM-mapping, the port supports
banking, control registers, and even coprocessors.

## Address regions

- **Left cartridge**: `$A000`-`$BFFF` (8 KB).  Present on every
  model in the family.
- **Right cartridge**: `$8000`-`$9FFF` (8 KB).  Only the Atari 800
  has a physical right slot; 400 / XL / XE do not.  16 KB carts
  on the 800 use both slots simultaneously; on XL/XE they remap
  the right-slot data into the left window via internal banking.
- **CCTL** (Cartridge Control): `$D500`-`$D5FF`.  Both read and
  write — the cartridge decodes the address and decides what to
  do.  Most banking schemes live here.

## The false-read bank-switch warning

**Cartridges typically trigger bank switches on a READ to `$D500`-
`$D5FF`.**  This is true for AtariMax, SIC!, MyIDE-II, and many
others.  The hazard:

- `LDA $D5FF,X` with X=8 does `LDA $D507` **after** the indexed
  addressing's dummy read.  On NMOS 6502, indexed reads do a
  *first* dummy read at the un-adjusted address (`$D5FF` here),
  then the adjusted read at `$D507`.  Both reads can fire bank
  switches.
- `LDA (zp),Y` and `LDA $D5FF,Y` have the same problem.
- A **display list** with `$D5xx` bytes in it can crash the system
  — ANTIC's DMA reads count as bus reads, and an LMS pointing at
  `$D500` (e.g. via a stale value) silently triggers banking on
  every fetched byte.

Defensive pattern when accessing addresses near the banked range:

```
    ldx #$08
    stx ?              ; preserve X if needed
    lda $D507          ; direct absolute read — no dummy read
```

Rather than:

```
    ldx #$08
    lda $D5FF,X        ; the ",X" form does a false read at $D5FF
```

## Cartridge power-on state

Cartridges arrive in **indeterminate banking state** when the
machine powers on.  No reset signal reaches the cart port — every
cart that supports banking must include either a power-on default
or a physical hardware button to reset its internal state.

**Late-hardware-reset pitfall**: some cartridges take a few
milliseconds to settle into their default bank.  If the OS starts
running cart code before that settles, the wrong code executes.
Ultimate1MB's BIOS adds enough delay to hide this issue; bare
machines may not.

## Standard cartridge types (no special hardware)

### 8 KB unbanked

The simplest: ROM appears at `$A000`-`$BFFF`, no banking.  Cart
trailer at `$BFFA`-`$BFFF` provides entry points.  River Raid is
this format.

```
$BFFA-$BFFB  CARTCS   Cold-start vector (OS jumps here after init)
$BFFC        CART     "Cart present" flag.  Must be $00.
$BFFD        CARTFG   Option byte (bit definitions below)
$BFFE-$BFFF  CARTAD   Init vector (OS JSRs here if CARTFG bit 0 set)
```

CARTFG bit definitions:

```
D7   Init on COLD start only (skip on warm start)
D2   Boot disk first before running cart
D0   Call CARTAD as JSR (init routine), then jump CARTCS
```

A typical cart leaves D7=1 (cold-start only).  Setting D0 in
addition means "run my init routine first, then run my main code".

### 16 KB cartridges

Map at `$8000`-`$BFFF`.  On the 800 this uses both physical
cartridge slots; on XL/XE the right slot's data is remapped via
internal banking into the left window.

### XEGS format (8 KB bank + fixed 8 KB top)

The Atari XEGS bundle was built for 32 KB or 64 KB carts where:

- The top 8 KB at `$B000`-`$BFFF` is fixed (always the same bank).
- The bottom 8 KB at `$A000`-`$AFFF` is bank-switched.

Banking happens via writes to any `$D500`-`$D5FF` address — bank
number = value written.

### OSS A format

Multiple 4 KB banks at `$A000`-`$AFFF` + a fixed top bank at
`$B000`-`$BFFF`.  Used by OSS productivity carts.

## AtariMax 1Mbit (128 KB)

Banked 8 KB window at `$A000`-`$BFFF`.  Banking through R/W to
`$D500`-`$D51F`:

```
D7:D5  unused
D4     Disable cart  (1 = cart disabled, RAM exposed)
D3:D0  Bank select   (0-15)
```

Flash chip: AMD Am29F010 or Micron M29F010B.

## AtariMax 8Mbit (1 MB)

Similar to 1Mbit but with 7 bank bits:

```
D7     Disable cart
D6:D0  Bank select (0-127)
```

Flash chip: AMD Am29F040B or Bright BM29F040.

## AtariMax MyIDE-II

512 KB flash + 512 KB RAM + CompactFlash interface.  Significantly
more complex banking scheme:

### CF ATA register window

`$D500`-`$D507`: 8-bit ATA register interface to the CompactFlash
card.

### Two banking windows

- `$D508` write: bank for `$A000`-`$BFFF` (6-bit bank number).
- `$D50A` write: bank for `$8000`-`$9FFF`.

### "Keyhole" window

`$D580`-`$D5FF` is a 128-byte bank-selectable peephole into
flash/RAM, controlled by:

- `$D50C` low byte / `$D50D` high byte: keyhole base address
  (full 19-bit pointer into RAM or flash).

### Mode control

`$D50F`:

```
D7:D6  Left mode  ($A000 window):  00 Flash, 01 RAM r/w,
                                    10 RAM r/o, 11 Disabled
D5:D4  Right mode ($8000 window):  same encoding
D3:D2  unused
D1:D0  Keyhole mode:               00 RAM r/w, 01 RAM r/o,
                                    10 Flash, 11 Disabled
       (note: different encoding from left/right!)
```

### Reset and power

`$D50E`:

```
D7:D2  unused
D1     CF power     (rising edge required)
D0     CF reset     (rising edge required to deassert)
```

Init sequence: write `$00` → `$02` → `$03`.

## SIC! (Super Inexpensive Cartridge)

128 / 256 / 512 KB flash.  Both 8 KB windows banked together as a
single 16 KB unit.  Banking via `$D500`-`$D51F`:

```
D7     Flash write enable
D6     Right window enable (INVERTED: 0 = enabled)
D5     Left window enable
D4:D0  Bank select
```

Flash chip: Winbond 29C020.

## SIDE 1 / SIDE 2

SDX (SpartaDOS X) emulation + CompactFlash.  Both versions emulate
a stacked SDX pass-through cart that is "below" a normal cart in
the bank-switching pipeline.

### SIDE 1 registers ($D5E0-$D5FF)

```
$D5E0  SDX banking   (write only)
$D5E2  SPI bus       (SD-over-SPI)
$D5E4  Cart banking
$D5F0-$D5F7  CF ATA registers
$D5F8-$D5FB  CF reset
$D5FC-$D5FF  Signature: "SIDE" or " IDE"
```

### SIDE 2 differences from SIDE 1

- `$D5E1` is readable (SIDE 1 SDX banking is write-only).
- `$D5E4` is r/w.
- `$D5E4` bit 6 enables 16 KB banking mode.
- `$D5F8` is the version-detect register (returns `$32` on SIDE 2).

### Floating-bus warning

SIDE 1 does not respond at `$D5F8`.  DMA reads (or other floating-
bus reads) at that address can return `$32` randomly, falsely
identifying the cart as SIDE 2.  Software detection should use
the `$D5FC-FF` signature *and* the `$D5F8` version, both.

## SIDE 3

The latest generation: SD card + 8 MB MX29LV640ET flash + 2 MB RAM
+ DMA engine + RTC (MCP7951X).

### Cartridge emulation modes

`$D5F7` bits D2:D0 select an emulation mode for the cart window:

```
%000  Standard 8K / 16K (no banking)
%001  Williams 8K
%010  XEGS / BBSB
%100  MegaCart 16K
```

This lets SIDE 3 act as **any** older cart format from disk-loaded
ROMs.

### DMA engine

- SD-to-memory: 1 cycle per byte.
- Memory-to-memory: 2 cycles per byte.
- AND/XOR masks for fills.

### Recovery mode

Hold the cartridge push-button during power-on to enable recovery
mode — disables Window B, makes the cart easier to recover from
a bad flash.

## Corina

1 MB flash, or 512 KB flash + 512 KB RAM.  16 KB window at
`$8000`-`$BFFF`.  Banking at `$D500`:

```
D7     Disable
D6:D5  Mode:  00 = ROM banks 0-31
              01 = ROM banks 32-63 or RAM banks 0-31
              10 = EEPROM banks (8 KB, directly writable)
              11 = reserved
D4:D0  16 KB bank within the selected mode
```

The EEPROM mode lets games save state directly in cart memory
without requiring disk I/O.

## R-Time 8

Real-time clock cartridge.  M3002-16PI RTC at `$D5B8`-`$D5BF`.
**4-bit data bus** — only the low 4 bits of each byte are valid;
mask the upper 4.

BCD-encoded.  Register layout:

```
$0  Seconds
$1  Minutes
$2  Hours
$3  Day of month
$4  Month
$5  Year
$6  Day of week
$7  Week
```

Access pattern: read or write happens in two nibbles (high, low)
to the same register.  Each operation must be preceded by 2
dummy reads to reset the chip's internal state machine.

## Veronica

A 65C816 coprocessor cartridge with 128 KB RAM.

- Effectively a 65C802 (bank ignored), 14 MHz = 8× main clock.
- 64 KB reserved for the 65C816 + 64 KB shared in two 32 KB banks
  (swappable, each split into 16 KB halves).
- 6502 sees windows at `$8000`-`$9FFF` and `$A000`-`$BFFF`
  (8 KB each).
- 65C816 sees a 32 KB window at either `$4000`-`$7FFF` or
  `$C000`-`$FFFF` (selected by D6 of `$0200` in 65C816 space).
- **Never the same memory visible to both CPUs at the same time**
  — bank swap moves it.
- Single shared semaphore: bit 7 of a control register, **inverted
  on the two sides** (6502 sees `0`, 65C816 sees `1` simultaneously).

Bootstrap: 65C816 held in reset.  6502 uploads code to
`$A000`-`$BFFF`, swaps banks, releases reset → 65C816 executes
from its `$FFFC` vector.

**Concurrency warning**: 6502 RMW instructions (INC, DEC, etc.)
are **not safe** on shared data — either CPU can swap mid-
instruction.  No atomic primitives.

V1 is asynchronous (corruption possible during in-progress
access); V2 is synchronous.

## CAR file format

The `.car` file format wraps a cartridge ROM with a 16-byte
header:

```
$00-$03  Magic: "CART"
$04-$07  Cartridge type code (32-bit big-endian)
$08-$0B  Payload checksum (32-bit big-endian, simple byte sum)
$0C-$0F  Reserved (zero)
$10-...  ROM data
```

Tools that work with raw ROMs (`tools/disasm.py` included) need
the header stripped first:

```
dd if=cart.car of=cart.bin bs=16 skip=1
```

The cart type code identifies which mapper to emulate — see the
Altirra source `src/h/at/atcore/cart.h` for the canonical list.

## Cart trailer in detail

For an 8 KB unbanked cart, the trailer at `$BFFA`-`$BFFF` is
mandatory:

```
$BFFA  CARTCS low      Cold-start vector low byte
$BFFB  CARTCS high     Cold-start vector high byte
$BFFC  CART            "Cart present" flag (must be $00)
$BFFD  CARTFG          Option byte:
                         D7  Init on cold start only (1 = yes)
                         D2  Boot disk first
                         D0  Call init routine
$BFFE  CARTAD low      Init routine vector low
$BFFF  CARTAD high     Init routine vector high
```

OS dispatch:

1. After OS power-on init, check if cart is mapped (TRIG3 = 1 on
   XL/XE; physical detection on 400/800).
2. If cart is mapped and `$BFFC` = `$00`, this is a valid cart.
3. If CARTFG bit 0 is set, `JSR (CARTAD)` to run the init routine.
4. If CARTFG bit 2 is **clear**, boot any inserted disk first.
5. `JMP (CARTCS)` to enter the cart's main code.

River Raid sets CARTFG = `$80` (bit 7 only): cold-start only, no
init routine, no disk boot.  OS jumps directly to `(CARTCS)` =
`$A000`.

## See also

- [system-architecture.md](system-architecture.md) — full address
  map.
- [cpu-6502.md](cpu-6502.md) — false-read mechanism in indexed
  addressing.
- [internal-devices.md](internal-devices.md) — Ultimate1MB's
  SDX emulation (related to SIDE cart banking).
