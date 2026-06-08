; ---------------------------------------------------------------------------
; symbols.inc — Atari 8-bit hardware register and OS shadow-vector equates
;
; Generic to any Atari 8-bit cartridge.  Includes:
;   * GTIA $D000-$D01F  (with read-side aliases for the dual-purpose regs)
;   * POKEY $D200-$D20F (with read-side aliases)
;   * PIA   $D300-$D303
;   * ANTIC $D400-$D40F
;   * OS page-2 shadow vectors and timer counts ($0200-$0228)
;
; Convention: write-side names are used by default in the disassembler.
; Where a read returns something different from what a write controls,
; an additional "read alias" equate is provided with the same address.
; Source-readers should treat `lda colpm2` as "read TRIG2-via-PAL-bit-7"
; only when a comment confirms the intent — the equate name reflects the
; *write* semantic, not the read.
;
; Equate values verified against src/h/at/atcore/ksyms.h.
; ---------------------------------------------------------------------------

; --- GTIA write registers ($D000-$D01F) ------------------------------------
hposp0    = $D000     ; player 0 horizontal position
hposp1    = $D001     ; player 1 horizontal position
hposp2    = $D002     ; player 2 horizontal position
hposp3    = $D003     ; player 3 horizontal position
hposm0    = $D004     ; missile 0 horizontal position
hposm1    = $D005     ; missile 1 horizontal position
hposm2    = $D006     ; missile 2 horizontal position
hposm3    = $D007     ; missile 3 horizontal position
sizep0    = $D008     ; player 0 size (00=1x, 01=2x, 11=4x)
sizep1    = $D009     ; player 1 size
sizep2    = $D00A     ; player 2 size
sizep3    = $D00B     ; player 3 size
sizem     = $D00C     ; all four missile sizes (2 bits each: m3 m2 m1 m0)
grafp0    = $D00D     ; player 0 graphics byte
grafp1    = $D00E     ; player 1 graphics byte
grafp2    = $D00F     ; player 2 graphics byte
grafp3    = $D010     ; player 3 graphics byte
grafm     = $D011     ; missile graphics (2 bits per missile)
colpm0    = $D012     ; player/missile 0 colour+luminance
colpm1    = $D013     ; player/missile 1 colour+luminance
colpm2    = $D014     ; player/missile 2 colour+luminance
colpm3    = $D015     ; player/missile 3 colour+luminance
colpf0    = $D016     ; playfield colour 0
colpf1    = $D017     ; playfield colour 1
colpf2    = $D018     ; playfield colour 2
colpf3    = $D019     ; playfield colour 3
colbk     = $D01A     ; playfield background colour
prior     = $D01B     ; priority + GTIA mode select (bits 6-7)
vdelay    = $D01C     ; vertical-delay flags (per object, for half-DLI lines)
gractl    = $D01D     ; GRAphics ConTroL (bit0=missile DMA, bit1=player DMA, bit2=latch trig)
hitclr    = $D01E     ; write any value to clear collision registers
consol    = $D01F     ; console-key output (low 4 bits = speaker bit + 3 LED bits)

; --- GTIA read registers ($D000-$D01F) -------------------------------------
;     (same addresses as the writes — different meaning when LDA'd)
m0pf      = $D000     ; missile 0 to playfield collisions (bit per playfield)
m1pf      = $D001     ; missile 1 to playfield
m2pf      = $D002     ; missile 2 to playfield
m3pf      = $D003     ; missile 3 to playfield
p0pf      = $D004     ; player 0 to playfield
p1pf      = $D005     ; player 1 to playfield
p2pf      = $D006     ; player 2 to playfield
p3pf      = $D007     ; player 3 to playfield
m0pl      = $D008     ; missile 0 to player collisions
m1pl      = $D009     ; missile 1 to player
m2pl      = $D00A     ; missile 2 to player
m3pl      = $D00B     ; missile 3 to player
p0pl      = $D00C     ; player 0 to player (bit per other player)
p1pl      = $D00D     ; player 1 to player
p2pl      = $D00E     ; player 2 to player
p3pl      = $D00F     ; player 3 to player
trig0     = $D010     ; joystick 0 trigger (0 = pressed)
trig1     = $D011     ; joystick 1 trigger
trig2     = $D012     ; joystick 2 trigger
trig3     = $D013     ; joystick 3 trigger
pal_flag  = $D014     ; bit 1 = 0 on PAL machines, 1 on NTSC

; --- POKEY write registers ($D200-$D20F) -----------------------------------
audf1     = $D200     ; voice 1 frequency
audc1     = $D201     ; voice 1 control (distortion bits 4-7, volume 0-3)
audf2     = $D202     ; voice 2 frequency
audc2     = $D203     ; voice 2 control
audf3     = $D204     ; voice 3 frequency
audc3     = $D205     ; voice 3 control
audf4     = $D206     ; voice 4 frequency
audc4     = $D207     ; voice 4 control
audctl    = $D208     ; audio global control (clocks, hi-pass, 9/17-bit poly)
stimer    = $D209     ; start timer (any write resets POKEY counters)
skres     = $D20A     ; reset SKSTAT flags (any write)
potgo     = $D20B     ; start POT scan
serout    = $D20D     ; serial-output byte
irqen     = $D20E     ; IRQ-enable bits (writes set enables, set bit clears pending IRQ)
skctl     = $D20F     ; serial+keyboard control

; --- POKEY read registers ($D200-$D20F) -----------------------------------
pot0      = $D200     ; pot 0 counter
pot1      = $D201
pot2      = $D202
pot3      = $D203
pot4      = $D204
pot5      = $D205
pot6      = $D206
pot7      = $D207
allpot    = $D208     ; status: 0=pot ready (one bit per pot)
kbcode    = $D209     ; keyboard scancode (last key pressed)
random    = $D20A     ; 8-bit random (top byte of 9/17-bit poly counter)
serin     = $D20D     ; serial-input byte
irqst     = $D20E     ; IRQ status (active sources)
skstat    = $D20F     ; serial+keyboard status

; --- PIA $D300-$D303 -------------------------------------------------------
porta     = $D300     ; joysticks 0/1 directions (read), or DDR (when PACTL bit2=0)
portb     = $D301     ; joysticks 2/3 directions (XL/XE: MMU bank-select)
pactl     = $D302     ; port-A control (bit2: 0=DDR mode, 1=data mode)
pbctl     = $D303     ; port-B control

; --- ANTIC $D400-$D40F -----------------------------------------------------
dmactl    = $D400     ; DMA control (bits: playfield width, missile/player DMA, DL DMA)
chactl    = $D401     ; character control (bits 0-2: blank, invert, mirror)
dlistl    = $D402     ; display-list address low
dlisth    = $D403     ; display-list address high
hscrol    = $D404     ; horizontal scroll register (0-15 colour clocks)
vscrol    = $D405     ; vertical scroll register
pmbase    = $D407     ; player-missile base page ($08 → P/M at $0800)
chbase    = $D409     ; character-set base page ($E0 → ROM font at $E000)
wsync     = $D40A     ; wait for horizontal sync (any write blocks CPU until next line)
vcount    = $D40B     ; vertical line counter (scanline / 2)
penh      = $D40C     ; light-pen horizontal latch
penv      = $D40D     ; light-pen vertical latch
nmien     = $D40E     ; NMI-enable bits (bit6=VBI, bit7=DLI, bit5=reset)
nmires    = $D40F     ; NMI reset (write any) / read = NMIST (interrupt status)

; --- OS page-2 shadow vectors and timer counts -----------------------------
vdslst    = $0200     ; display-list interrupt vector (16-bit)
vprced    = $0202     ; serial proceed-line IRQ
vinter    = $0204     ; serial interrupt-line IRQ
vbreak    = $0206     ; BRK-opcode handler
vkeybd    = $0208     ; keyboard IRQ
vserin    = $020A     ; serial-input data ready IRQ
vseror    = $020C     ; serial-output buffer empty IRQ
vseroc    = $020E     ; serial-output complete IRQ
vtimr1    = $0210     ; POKEY timer 1 IRQ
vtimr2    = $0212     ; POKEY timer 2 IRQ
vtimr4    = $0214     ; POKEY timer 4 IRQ
vimirq    = $0216     ; immediate IRQ vector (entry point for all maskable interrupts)
cdtmv1    = $0218     ; count-down timer 1 value (16-bit, ticked each VBI)
cdtmv2    = $021A     ; count-down timer 2 value
cdtmv3    = $021C
cdtmv4    = $021E
cdtmv5    = $0220
vvblki    = $0222     ; immediate vertical-blank vector
vvblkd    = $0224     ; deferred vertical-blank vector
cdtma1    = $0226     ; timer-1 expiry JSR target
cdtma2    = $0228     ; timer-2 expiry JSR target
