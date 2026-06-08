# Atari 8-bit register reference map

A complete bit-by-bit reference for every hardware register on the
custom chips.  This is the "look up the bit" document; for
conceptual context see the per-chip docs (`antic.md`, `gtia.md`,
`pokey.md`, `pia-sio.md`).

## GTIA ($D000-$D01F)

| Addr  | R     | W      | Notes |
|-------|-------|--------|-------|
| $D000 | M0PF  | HPOSP0 | Player 0 H pos / missile→PF collision |
| $D001 | M1PF  | HPOSP1 | $80 = centre.  Narrow PF: $40-$BF, Normal: $30-$CF, Wide: $22-$DD |
| $D002 | M2PF  | HPOSP2 | M*PF / P*PF bits 0-3 = PF0-PF3 |
| $D003 | M3PF  | HPOSP3 | No PF collisions in GTIA 9/11. Normal in mode 10. |
| $D004 | P0PF  | HPOSM0 | In hires modes 2/3/F: mono PF treats all set bits as PF2 |
| $D005 | P1PF  | HPOSM1 | Player→PF collisions; missile positions |
| $D006 | P2PF  | HPOSM2 | |
| $D007 | P3PF  | HPOSM3 | |
| $D008 | M0PL  | SIZEP0 | D1:D0 = 00 normal, 01 double, 10 normal, 11 quadruple |
| $D009 | M1PL  | SIZEP1 | M*PL/P*PL bits 0-3 = P0-P3 (player can't collide with self → bit always 0) |
| $D00A | M2PL  | SIZEP2 | Mid-shift size changes take effect immediately |
| $D00B | M3PL  | SIZEP3 | |
| $D00C | P0PL  | SIZEM  | Missile sizes packed: D7:D6 M3, D5:D4 M2, D3:D2 M1, D1:D0 M0 |
| $D00D | P1PL  | GRAFP0 | Player 0 graphics, 8 bits MSB-first |
| $D00E | P2PL  | GRAFP1 | |
| $D00F | P3PL  | GRAFP2 | |
| $D010 | TRIG0 | GRAFP3 | D0 trigger inverted (0 = active) |
| $D011 | TRIG1 | GRAFM  | Missile graphics: D7:D6 M3, D5:D4 M2, D3:D2 M1, D1:D0 M0 |
| $D012 | TRIG2 | COLPM0 | XL: TRIG2 always 1.  XEGS: keyboard-detached sense. Colour byte: hue D7:D4, luma D3:D1, D0 ignored |
| $D013 | TRIG3 | COLPM1 | XL/XE: TRIG3 = cart detect (1 if $A000-$BFFF mapped) |
| $D014 | PAL   | COLPM2 | %0001 = PAL, %1111 = NTSC.  Only bits 1-3 guaranteed. |
| $D015 |       | COLPM3 | |
| $D016 |       | COLPF0 | In ANTIC 2/3/F: COLPF2 = background, 1-bit replaces luma with COLPF1 |
| $D017 |       | COLPF1 | |
| $D018 |       | COLPF2 | |
| $D019 |       | COLPF3 | |
| $D01A |       | COLBK  | Background (HBLANK / VBLANK) |
| $D01B |       | PRIOR  | D7:D6 GTIA mode, D5 multi-colour player, D4 fifth player, D3:D0 priority (one-hot) |
| $D01C |       | VDELAY | 8 bits (P3,P2,P1,P0,M3,M2,M1,M0).  2-line DMA: set bit = load only on odd lines.  No effect on 1-line / CPU writes |
| $D01D |       | GRACTL | D0 missile DMA, D1 player DMA, D2 trigger latch. **Both GRACTL AND DMACTL must be set** for P/M data |
| $D01E |       | HITCLR | Strobe: clears all collision regs |
| $D01F | CONSOL | CONSOL | D3 = speaker, D2 = OPT, D1 = SEL, D0 = STA. Read 0 = pressed. OS writes $08. **XL: no internal speaker → TV audio** |

### PRIOR ($D01B) detailed

```
D7:D6  GTIA mode select
        %00 normal (use ANTIC mode as-is)
        %01 GTIA 9  — 16 luminance per pixel (with COLBK hue)
        %10 GTIA 10 — 9-colour LUT mode
        %11 GTIA 11 — 16 hue per pixel (with COLBK luma)

D5     Multi-colour player (P0+P1 OR colour, P2+P3, M0+M1, M2+M3)
D4     Fifth player (missiles share COLPF3 colour)

D3:D0  Priority (one-hot — exactly one bit should be set):
        %0000 mix:  P0/P1 ORs PF0/PF1, P2/P3 ORs PF2/PF3
        %0001 P*  > PF*  > BAK
        %0010 P0/P1 > PF* > P2/P3 > BAK
        %0100 PF* > P*  > BAK
        %1000 PF0/PF1 > P* > PF2/PF3 > BAK
        Conflicting (multi-set) → typically BLACK
```

### CONSOL ($D01F) detailed

```
D3  Speaker (write 0 = click, 1 = silent)
D2  OPTION key (read 0 = pressed)
D1  SELECT key
D0  START key

Write: 0 drives bit to ground, 1 leaves it floating (input mode)
Read: bit reflects current key state
OS writes $08 to enable speaker drive and leave keys readable.

XL/XE: no internal speaker — bit 3 goes to TV audio mix.
5200: bits used solely as OUTPUTS for controller selection.
```

## POKEY ($D200-$D20F)

| Addr  | R      | W      | Notes |
|-------|--------|--------|-------|
| $D200 | POT0   | AUDF1  | Paddle 0 read (1-228) / Ch1 frequency |
| $D201 | POT1   | AUDC1  | See AUDC details below |
| $D202 | POT2   | AUDF2  | |
| $D203 | POT3   | AUDC2  | |
| $D204 | POT4   | AUDF3  | |
| $D205 | POT5   | AUDC3  | |
| $D206 | POT6   | AUDF4  | |
| $D207 | POT7   | AUDC4  | |
| $D208 | ALLPOT | AUDCTL | See details below |
| $D209 | KBCODE | STIMER | KBCODE: D7 ctrl, D6 shift, D5:D0 scancode.  STIMER: any write restarts all timers, forces output FFs to 0 |
| $D20A | RANDOM | SKRES  | RANDOM: top 8 bits of poly counter.  $00 unique; other values appear twice.  SKRES: clear SKSTAT bits 5-7 |
| $D20B |        | POTGO  | Strobe: dump pot caps, restart counters → POT0-7 = 0, ALLPOT = $FF until each pot done |
| $D20D | SERIN  | SEROUT | SERIN clears data-ready flag.  2 consecutive bytes without read → second overwrites first (does NOT set overrun unless IRQ active) |
| $D20E | IRQST  | IRQEN  | See details below |
| $D20F | SKSTAT | SKCTL  | See details below |

### AUDC ($D201/D203/D205/D207) detailed

```
D7:D5  Distortion mode (8 options):
        %000 poly-5 + poly-17 (or +poly-9 if AUDCTL D7) — noise
        %001 poly-5 only — 5-bit periodic
        %010 poly-5 + poly-4
        %011 poly-5 + (poly-17 or poly-9)
        %100 poly-17 or poly-9 only — white noise
        %101 pure tone (always 1 from poly-5)
        %110 poly-4 only — 4-bit periodic
        %111 poly-17 or poly-9 (same as %100)
D4     Volume-only mode (1 = ignore shifter, steady output)
D3:D0  Volume 0-15
```

### AUDCTL ($D208) detailed

```
D7  Use poly-9 instead of poly-17 (changes noise character)
D6  Channel 1 high-pass via channel 3
D5  Channel 2 high-pass via channel 4
D4  Link channels 1+2 (16-bit timer: AUDF1 low, AUDF2 high)
D3  Link channels 3+4 (16-bit timer: AUDF3 low, AUDF4 high)
D2  Channel 3 uses 1.79 MHz clock
D1  Channel 1 uses 1.79 MHz clock
D0  Slow clock 15 KHz (default 64 KHz)
```

### IRQEN ($D20E write) / IRQST ($D20E read) detailed

```
Bits (same layout for both):
  D7  BRK key
  D6  Keyboard data ready
  D5  Serial input data ready
  D4  Serial output buffer empty
  D3  Serial output transmit complete (NOT LATCHED — real-time)
  D2  Timer 4 underflow
  D1  Timer 2 underflow
  D0  Timer 1 underflow

IRQEN: write 1 to enable, 0 to disable + clear pending.
IRQST: 0 = pending (INVERTED).
Disabling a source clears the IRQST bit, EXCEPT bit 3 (xmit
complete, which is real-time, not latched).
```

### SKCTL ($D20F write) / SKSTAT ($D20F read) detailed

```
SKCTL bits:
  D7    Force break (pulls serial output low)
  D6:D5 Serial clock mode (external clock for MidiMate 31250 baud)
  D4    Async receive enable (use T4 as input clock, reset T3+T4
        on start bit)
  D3    Two-tone mode (cassette FSK)
  D2    Fast pot scan (2 scanlines vs 228)
  D1    Keyboard scan enable
  D0    Debounce enable

  $00 = special initialise state.

SKSTAT bits:
  D7    Frame error (0 = error)
  D6    Keyboard overrun
  D5    Serial input overrun
  D4    Serial input data line (real-time)
  D3    SHIFT key (0 = depressed)
  D2    Any non-modifier key currently depressed (0 = down)
  D1    Serial input shift register busy
  D0    Always reads 1
```

### Serial format

```
10-bit frame: 1 start + 8 data LSB-first + 1 stop, no parity
Default 19,200 baud (POKEY divisor $28)
Actual: 19,040 NTSC / 18,866 PAL
```

## PIA 6520 ($D300-$D303, mirrored 64×)

| Addr  | R/W   | Notes |
|-------|-------|-------|
| $D300 | PORTA | Joystick 1+2 (XL/XE) / DDRA (when PACTL D2 = 0). DDR + output cleared on reset.  Output register cannot be read (input read returns external state, or DDR value if floating) |
| $D301 | PORTB | Joystick 3+4 (800 only) / DDRB or MMU (XL/XE) — see below |
| $D302 | PACTL | See below |
| $D303 | PBCTL | Same layout, controls CB1/CB2 instead |

### PORTB on XL/XE

```
D0  Kernel ROM enable
D1  BASIC ROM enable (0 = BASIC enabled)
D2  130XE ext mem bank bit 0
D3  130XE ext mem bank bit 1
D4  CPU ext mem enable
D5  ANTIC ext mem enable
D6  reserved (1200XL: LED 1)
D7  Self-test ROM enable (0 = enable $D000-$D7FF → $5000-$57FF)
```

### PACTL ($D302) / PBCTL ($D303)

```
D7    IRQA1 status (R/O).  1 if CA1/CB1 IRQ pending.
D6    IRQA2 status (R/O).  1 if CA2/CB2 IRQ pending.
D5:D3 CA2 / CB2 I/O mode:
        000 input, IRQ on negative edge
        001 input, IRQ on positive edge
        010 input, no IRQ on negative edge
        011 input, no IRQ on positive edge
        100 output: PACTL = lower on PORTA read.
                    PBCTL = lower on PORTB write.
        101 output: pulse low one cycle on PORTA/B access
        110 output: assert low continuous (motor / command active)
        111 output: assert high continuous (motor / command negated)
D2    PORTA/B address selects:
        0 = DDR
        1 = data register
D1    CA1 / CB1 edge mode:
        0 = IRQ on negative edge
        1 = IRQ on positive edge
D0    CA1 / CB1 IRQ enable
```

### PIA SIO wiring

```
CA1 input  ← SIO PROCEED       (peripheral → CPU, e.g. 1030 modem)
CA2 output → SIO MOTOR         (cassette motor, active low)
CB1 input  ← SIO INTERRUPT     (peripheral → CPU)
CB2 output → SIO COMMAND       (active low during command frame)
```

## ANTIC ($D400-$D40F)

| Addr  | R      | W      | Notes |
|-------|--------|--------|-------|
| $D400 |        | DMACTL | See below |
| $D401 |        | CHACTL | See below |
| $D402 |        | DLISTL | DL fetch address low |
| $D403 |        | DLISTH | DL fetch address high.  **10-bit counter — DL must not cross 1KB boundary without JMP**.  Writes immediate; recommend VBLANK only |
| $D404 |        | HSCROL | D3:D0 horiz scroll 0-15 cclks.  Affects mode lines with DL bit 4.  Display delayed 1 cycle per 2 cc; odd values shifted by 1 cycle.  Odd values in GTIA modes → unexpected pixel boundaries |
| $D405 |        | VSCROL | D3:D0 vert scroll.  Affects mode lines with DL bit 5 + next line.  First line: index of first row to display.  Last line: extends by N rows at bottom.  **All 4 bits significant in ALL modes** (manual is wrong about 3 bits for 8-line modes).  **Must be written by cycle 0 of starting line AND by cycle 109 to end region** |
| $D407 |        | PMBASE | D7:D2 → A15:A10 (2-line, 1KB align) or D7:D3 → A15:A11 (1-line, 2KB align).  Bit 2 changeable in 1-line mode; takes effect on switch to 2-line |
| $D409 |        | CHBASE | D7:D2 → A15:A10 (modes 2-5, 1KB align, 128 chars) or D7:D1 → A15:A9 (modes 6-7, 512B align, 64 chars) |
| $D40A |        | WSYNC  | Halts CPU until HBLANK.  CPU released cycle 105.  DMA contention can delay restart to cycle 107.  6502 services interrupts only at instruction end → WSYNC causes long IRQ delays; problematic inside DLIs |
| $D40B | VCOUNT |        | Bits 1-8 of vertical position (÷ 2).  NTSC 0-131, PAL 0-156.  Increments on cycle 110 |
| $D40E |        | NMIEN  | D7 DLI enable, D6 VBI enable.  Auto-disabled on system reset.  Reset NMI cannot be masked |
| $D40F | NMIST  | NMIRES | NMIST: D7 DLI, D6 VBI, D5 system reset (**400/800 ONLY** — XL/XE reset goes elsewhere).  Lower bits all 1.  DLI auto-cleared when VBI set at scan line 248 — no NMIRES needed for DLI.  NMIRES: any write clears NMIST bits |

### DMACTL ($D400) detailed

```
D5  Display list DMA enable
D4  P/M vertical resolution: 0 = 2-line, 1 = 1-line
D3  Player DMA enable
D2  Missile DMA enable (auto-enabled when D3=1 due to GTIA timing,
                        even if cleared explicitly)
D1:D0  Playfield width:
        00 = off
        01 = narrow (128 cc)
        10 = normal (160 cc)
        11 = wide   (192 cc, ~176 visible)
```

### CHACTL ($D401) detailed

```
D2  Vertical reflect (chars with name bit 7 = 1)
D1  Invert            (chars with name bit 7 = 1)
D0  Blank             (chars with name bit 7 = 1)
        Doesn't blink — only hides chars; toggle to blink.
        Mode 2/3 text only.
```

## Key timing constants

```
NTSC frame: 262 scanlines @ 59.94 Hz
PAL frame:  312 scanlines @ 49.86 Hz
Scanline:   114 CPU cycles = 228 colour clocks

ANTIC asserts RDY (HALT) on CPU for DMA cycles
CPU can use stolen cycles only for writes (read goes via cached bus)

DLI fires on last scan line of mode row if DL byte D7 = 1
VBI fires at scan line 248
VCOUNT increments at cycle 110
HSCROL/VSCROL must be set before scrolling region (cycle 0 of start)
WSYNC release: cycle 105 normally, 107 if DMA contention
```

## NTSC palette characteristics

```
16 hues × 8 luma levels = 256 colours
Hue 0 = grayscale (no colour signal)
Hue 1 = burst-determined orange-yellow on NTSC

Luma DAC resistor values:
  LUM0 = 36 KΩ
  LUM1 = 18 KΩ   (matched 2:1)
  LUM2 = 9.1 KΩ  (slight mismatch)
  LUM3 = 4.7 KΩ  (OFF by larger amount — luma 8-15 visibly darker)

No NTSC pedestal in GTIA: luma 0 = 0 IRE (blacker-than-black)
                          vs spec 7.5 IRE → dark hue shifts
```

### NTSC saturation by model

```
800XL    23.9 %
130XE    23.3 %
800      35.0 %   (weaker luma signal → more saturated colours)
400      30.6 %
```

## PAL palette characteristics

```
V axis inverted on alternating scanlines
Two decode methods: chroma blend (averages prev+current line) or
                    ignore (alternating stripes)
Swinging burst at 135° / 225°  (vs NTSC 180°)
PAL GTIA adds 90° phase shift

PAL hue 1 = orange (vs NTSC yellow-green)
Hues 1, 15 always same regardless of colour adjustment
Hues 3, 10 use different inverter settings on even/odd lines
  → lose colour when delay near zero
Wide jumps between hues 6/7 and hues 10/11
PAL ideal colour adjustment: 18-19° vs NTSC 22.5-27.5°
```

## NTSC vs PAL artifacting

```
NTSC subcarrier advances 1/2 cycle per hires pixel → 2-pixel pattern
PAL  subcarrier advances 5/8 cycle per hires pixel → 8-pixel pattern

Measured artifact offsets per model:
  800     0.132 µs (170°)
  800XL   0.251 µs (323°)
  130XE   0.185 µs (238°)
```

## Common OS shadow vectors (page 2)

```
$0200/01  VDSLST   DLI handler
$0202/03  VPRCED   PROCEED IRQ (PIA CA1) — 1030 modem
$0204/05  VINTER   INTERRUPT IRQ (PIA CB1) — 1030 modem
$0206/07  VBREAK   BRK instruction handler
$0208/09  VKEYBD   keyboard IRQ
$020A/0B  VSERIN   serial input data ready
$020C/0D  VSEROR   serial output buffer empty
$020E/0F  VSEROC   serial output transmit complete
$0210/11  VTIMR1   POKEY timer 1 IRQ
$0212/13  VTIMR2   POKEY timer 2 IRQ
$0214/15  VTIMR4   POKEY timer 4 IRQ
$0216/17  VIMIRQ   immediate IRQ entry (every maskable interrupt)
$0218/19  CDTMV1   countdown timer 1 value (16-bit jiffies)
$021A/1B  CDTMV2   countdown timer 2 value
$021C/1D  CDTMV3
$021E/1F  CDTMV4
$0220/21  CDTMV5
$0222/23  VVBLKI   immediate VBI (start of VBLANK)
$0224/25  VVBLKD   deferred VBI (after OS stage 1)
$0226/27  CDTMA1   countdown timer 1 JSR target
$0228/29  CDTMA2   countdown timer 2 JSR target
$022A     CDTMF3   timer 3 flag
$022C     CDTMF4   timer 4 flag
$022E     CDTMF5   timer 5 flag
$022F     SDMCTL   shadow of DMACTL
$0230/31  SDLSTL/H shadow of DLISTL/H
$0232     SSKCTL   shadow of SKCTL
$0234     LPENH    shadow of PENH
$0235     LPENV    shadow of PENV
$0236     BRKKY    BREAK key handler vector
$0238     VPIRQ    XL/XE PBI IRQ
```

## Disk DCB at $0300-$030B

```
$0300  DDEVIC   Device ID
$0301  DUNIT    Unit number
$0302  DCMND    Command code
$0303  DSTATS   Return status
$0304  DBUFLO   Data buffer pointer low
$0305  DBUFHI   Data buffer pointer high
$0306  DTIMLO   Timeout in 64ths of a second
$0307  DUNUSE   Unused
$0308  DBYTLO   Byte count low
$0309  DBYTHI   Byte count high
$030A  DAUX1    Auxiliary byte 1
$030B  DAUX2    Auxiliary byte 2
```

SIOV entry point: `JSR $E459`.

## 6502 vector table ($FFFA-$FFFF)

```
$FFFA-$FFFB   NMI vector    →  OS NMI handler
                              dispatches via NMIST to DLI / VBI / RESET
$FFFC-$FFFD   Reset vector  →  OS cold start
$FFFE-$FFFF   IRQ/BRK vector → OS IRQ handler
                              dispatches via IRQST + B flag
```

## See also

- [system-architecture.md](system-architecture.md) — model
  differences, memory map.
- Per-chip docs for the conceptual story behind these bits.
