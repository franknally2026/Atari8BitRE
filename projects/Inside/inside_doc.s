; =====================================================================
;  Inside  (v1, English)
;  XEX format, 37 segments, 37713 bytes
;  Author / Group : Spektra Poland (Remake), Sprite Software
;  Year           : 1989 / 1990 (Atari 8-bit demo / intro)
;
;  ANNOTATED DISASSEMBLY
;  ---------------------
;  This file is the byte-identical disassembly of the original XEX
;  (re-assembled with MADS it produces an XEX with the exact same
;  bytes as the original) with extensive commentary added.  The
;  underlying disasm comes from tools/disasm.py --disasm-all.
;
;
;  HIGH-LEVEL ARCHITECTURE
;  -----------------------
;  Inside is delivered as a chain of XEX segments wired together by
;  the DOS INITAD vector ($02E2/$02E3).  Each time DOS finishes loading
;  a segment, if INITAD has been written it JSRs through it; this lets
;  the program execute helper code in between the load steps without
;  needing a separate loader.
;
;  The chain looks like this:
;
;     seg 0   $BC00..$BC69  intro init code + intro text  (106 B)
;     seg 1   $02E2..$02E3  INITAD := $BC00               (runs seg 0)
;
;     seg 2   $0519..$06EF  the depacker                  (471 B)
;
;     === STAGE 1 ===
;     seg 3   $4000..$452A  compressed payload            (1323 B)
;     seg 4   $0500..$0507  depacker state struct
;     seg 5   $02E2..$02E3  INITAD := $0519               (runs depacker)
;     seg 6   $BD00..$BD35  bank-swap stub                (54 B)
;     seg 7   $02E2..$02E3  INITAD := $BD00               (runs swap stub)
;
;     === STAGE 2 ===
;     seg 8   $5800..$64C5  compressed payload            (3270 B)
;     seg 9   $0500..$0507  depacker state struct
;     seg 10  $02E2..$02E3  INITAD := $0519
;     seg 11  $BD00..$BD35  bank-swap stub
;     seg 12  $02E2..$02E3  INITAD := $BD00
;
;     === STAGE 3 ===
;     seg 13  $6800..$7E7F  compressed payload            (5760 B)
;     seg 14  $0500..$0507  depacker state struct
;     seg 15  $02E2..$02E3  INITAD := $0519
;     seg 16  $BD00..$BD35  bank-swap stub
;     seg 17  $02E2..$02E3  INITAD := $BD00
;
;     === STAGE 4 ===
;     seg 18  $2080..$3038  compressed payload            (4025 B)
;     seg 19  $0500..$0507  depacker state struct
;     seg 20  $02E2..$02E3  INITAD := $0519
;
;     === STAGES 5..8 ===  (raw, no bank-swap follows)
;     seg 21  $4000..$4DAD  compressed payload            (3502 B)
;     seg 22  $0500..$0507  depacker state struct
;     seg 23  $02E2..$02E3  INITAD := $0519
;     seg 24  $6000..$6C06  compressed payload            (3079 B)
;     seg 25  $0500..$0507  depacker state struct
;     seg 26  $02E2..$02E3  INITAD := $0519
;     seg 27  $8000..$91B2  compressed payload            (4531 B)
;     seg 28  $0500..$0507  depacker state struct
;     seg 29  $02E2..$02E3  INITAD := $0519
;     seg 30  $A000..$AE3E  compressed payload            (3647 B)
;     seg 31  $0500..$0507  depacker state struct
;     seg 32  $02E2..$02E3  INITAD := $0519
;
;     === FINAL ===
;     seg 33  $0480..$06FF  scratch / init data           (640 B)
;     seg 34  $0A00..$21FF  large RAM payload             (6144 B)
;     seg 35  $BC00..$BF2C  font/text/tables + RUNAD trampoline (813 B)
;     seg 36  $02E0..$02E1  RUNAD := $BF00                (entry point)
;
;
;  WHY THE BANK-SWAP STUB?
;  -----------------------
;  On Atari XL/XE the OS ROM sits at $C000..$CFFF and $D800..$FFFF.
;  Writing %1111_1110 ($FE) to PORTB ($D301) swaps the OS ROM out and
;  exposes the underlying RAM at $C000..$FFFF (clearing bit 0 of
;  PORTB).  The stub at $BD00 disables IRQ + DMA, sets PORTB=$FE,
;  copies $1000 bytes from $4000 to $C000, then restores PORTB and
;  IRQ.  Used for the first three load stages, whose decompressed
;  output lands in the $C000+ "hidden RAM" area.
;
;  WHY THE DEPACKER STATE STRUCT?
;  ------------------------------
;  Each stage writes 8 bytes to $0500.  These get copied into ZP at
;  $20..$27 by the depacker prologue at $0519.  The fields are:
;
;     $0500 / $20  = input start  lo (bytes are read top-down)
;     $0501 / $21  = input start  hi
;     $0502 / $22  = output end   lo  (output grows DOWNWARD)
;     $0503 / $23  = output end   hi
;     $0504 / $24  = input end    lo
;     $0505 / $25  = input end    hi
;     $0506 / $26  = decoder selector  ($60 = stages 1-2,
;                                       $E0 = stages 3-8)
;                    asl bits, msb first → which sub-decoders run
;                       bit 7 = run Huffman/2-bit-tree decoder ($05E5)
;                       bit 6 = run LZSS-style decoder         ($0677)
;                       bit 5 = run plain RLE decoder          ($06C6)
;     $0507 / $27  = expected XOR checksum of decompressed bytes
;
;  WHY OUTPUT GROWS DOWNWARD?
;  --------------------------
;  Because compressed data is read top-down (from $24/$25 toward
;  $20/$21), decompression naturally produces output running from
;  $22/$23 downward.  The first 25 bytes go into a ring buffer at
;  $0500..$0518 (used as a small "warm-up" history); subsequent
;  bytes are written via ($2B/$2C) which is pre-decremented.
;
;  After decompression of a stage, $24/$25 points to where output
;  started (the lowest written address).  Decoders A and B use that
;  value for back-reference distance arithmetic.
;
;  THE THREE DECODERS
;  ------------------
;  Decoder A (Huffman-like, at $05E5):
;     Read $3F=table size, $30/$31=count.  Build three lookup tables
;     at $BD00, $BE00, $BF00 (the second loaded by self-modifying the
;     STA $BD00,x at $066D to STA $BE00,x).  Then walk a bit stream;
;     each output symbol is decoded by reading two bits and indexing
;     into $BF00 / $BE00 / $BD00 with three layers of indirection.
;
;  Decoder B (LZSS-style, at $0677):
;     Read $3F=escape value.  In the byte stream, any byte != $3F is
;     a literal.  A $3F byte is followed by (X,offset_lo):
;       X=0          → literal $3F
;       X.bits[5..0] → match length (1..63)
;       X.bits[7..6] → high 2 bits of back-reference distance
;     Copy `length` bytes from current_out_pos - distance.
;
;  Decoder C (plain RLE, at $06C6):
;     Read $3F=escape value.  Bytes != $3F are literal.  A $3F byte
;     is followed by (count, value) — write `count` copies of value.
;     (No escape-as-literal special case here.)
;
;  WHY THREE STACKED DECODERS?
;  ---------------------------
;  All three are run sequentially on the SAME output stream, gated by
;  the $26 selector bitmap.  Stages 1-2 use B+C; stages 3-8 use A+B+C.
;  Each decoder consumes some prefix of the bitstream and writes some
;  output bytes; combined they implement a lightweight three-stage
;  decompressor (Huffman → LZSS → RLE, applied in order).
;
;
;  RUNTIME ENTRY (final stage)
;  ---------------------------
;  Segment 36 writes RUNAD := $BF00.  $BF00 is inside segment 35 and
;  is a 30-byte trampoline that:
;     1. copies $BC00..$BEFF to $0700..$09FF
;        (relocates fonts + tables out of the high-RAM area into
;         a stable RAM location below the program)
;     2. clears ATRACT ($0244 := 0)  — disables attract-mode dimming
;     3. seeds zero-page pointers $02/03, $0A/0B, $0C/0D := $8464
;     4. JMP $8464 — main program entry (inside segment 27 image)
;
;
;  BUILDING / VERIFYING
;  --------------------
;     mads inside_doc.s -o:inside.xex
;     cmp inside.xex "Inside (v1,en).xex"     # → identical
;
;  The byte-identical round-trip is preserved by NEVER deleting or
;  reorganising the data emitted by the disassembler — only comments
;  are added.
;
; =====================================================================


; ---- segment 0: $BC00-$BC69 (106 bytes) ----
; First-stage init.  The entire payload of this segment lives outside
; the routine: the data after RTS is BOTH the new display list AND
; the screen memory that DL points at.
;
; Behaviour:
;   1. Point the OS shadow SDLSTL/SDLSTH ($0230/$0231) at $BC10 — the
;      inline display list immediately after RTS.
;   2. Clear COLOR2 ($02C6, playfield-2 colour shadow, the ink for
;      ANTIC text modes) so the credit screen paints with a black
;      PF2 over the default blue PF4 background.
;   3. RTS.  DOS continues loading the next segment.
;
; The OS picks up the new SDLSTL on the next VBlank stage-2 service,
; so the credit screen appears immediately — before the depacker is
; even loaded.
;
; Layout of the data after RTS:
;
;   $BC10..$BC19  Display List (10 bytes)
;       $70 $70                  16 blank scan lines
;       $42 $1A $BC              ANTIC mode 2 + LMS → $BC1A
;       $70                      8  blank scan lines
;       $02                      ANTIC mode 2 (no LMS, continues)
;       $41 $10 $BC              JVB → loop to $BC10
;
;   $BC1A..$BC41  Screen RAM, row 0  (40 chars, mode-2 line)
;   $BC42..$BC69  Screen RAM, row 1  (40 chars, mode-2 line)
;
; Internal char codes (ATASCII for $00-$5F XOR $20; lowercase passes
; through at $60-$7F).  Decoded rows:
;
;     row 0 = "     Inside: (C) 1990 Spektra Poland    "
;     row 1 = "   Remake: (C) 1994 ANG Software        "
;
; So this is the boot-time credit screen.  "Inside" (1990) is by
; Spektra Poland; the version on disk is the 1994 remake by ANG
; Software.

	org $BC00

s00_L_BC00
	lda #$10              ; SDLSTL low  = $10
	sta $0230
	lda #$BC              ; SDLSTH high = $BC  →  display list at $BC10
	sta $0231
	lda #$00              ; COLOR2 := $00 (black PF2 ink)
	sta $02C6
	rts                   ; new DL picked up at next VBlank
	; --- display list ($BC10..$BC19) ---
	.byte $70,$70,$42,$1A,$BC,$70,$02,$41,$10,$BC
	; --- screen RAM row 0 ($BC1A..$BC41): "     Inside: (C) 1990 Spektra Poland    " ---
	.byte $00,$00,$00,$00,$00,$29
	.byte $6E,$73,$69,$64,$65,$1A,$00,$08,$23,$09,$00,$11,$19,$19,$10,$00
	.byte $33,$70,$65,$6B,$74,$72,$61,$00,$30,$6F,$6C,$61,$6E,$64,$00,$00
	; --- screen RAM row 1 ($BC42..$BC69): "   Remake: (C) 1994 ANG Software        " ---
	.byte $00,$00,$00,$00,$00,$00,$00,$32,$65,$6D,$61,$6B,$65,$1A,$00,$08
	.byte $23,$09,$00,$11,$19,$19,$14,$00,$21,$2E,$27,$00,$33,$6F,$66,$74
	.byte $77,$61,$72,$65,$00,$00,$00,$00,$00,$00

; End of cartridge image.


; ---- segment 1: $02E2-$02E3 (2 bytes) ----
	org $02E2
	.word $BC00 ; INITAD

; ---- segment 2: $0519-$06EF (471 bytes) ----
;
; THE DEPACKER (heart of the loader)
; ----------------------------------
; This is a three-pass, in-place sliding-buffer decompressor.  Each
; pass is gated by one bit of the selector byte at $26 (= byte 6 of
; the per-stage state struct loaded from $0500).
;
;   - pass A (bit 7 = bit shifted out FIRST): 2-bit-per-symbol tree
;     decoder using three jump-tables at $BD00/$BE00/$BF00 — a
;     Huffman/code-tree variant.
;   - pass B (bit 6): byte-stream with an escape value; on escape
;     read (X, offset_lo) → match length & distance, copy from
;     output - distance.  Classic LZSS.
;   - pass C (bit 5): plain RLE — on escape, read (count, value).
;
; Each pass is independent: ReadByte (=$0555) takes from the current
; source window, WriteByte (=$057B) writes UP toward $22/$23.  When
; a pass exhausts its source it self-aborts by restoring the saved
; stack pointer (`tsx/txs` to $2E) so it falls through to the next
; pass slot in the chain.
;
; In-place trick: $05A2 — called before each pass — copies the
; current input region ($20/21..$24/25) BACKWARDS into the upper
; end of the output region ($22/23 downward), with the top 25 bytes
; spilling into a ring buffer at $0500..$0518.  The destination
; pointer ($24/25) is then reset to $20/21 (=low end of buffer).
; Now WriteByte writes UP from low end, ReadByte reads UP from the
; relocated input (or from the ring once it's exhausted).  Because
; the input is on the RIGHT and output grows from the LEFT, the
; read pointer is always ahead of the write pointer as long as the
; data shrinks, and one pass's OUTPUT is the next pass's INPUT in
; the same buffer.
;
; State (zero-page) layout after the prologue at $0519 has loaded
; the per-stage state struct from $0500..$0507:
;
;   $20/$21  input start (low end of buffer, also = where output
;            will end up after each pass)
;   $22/$23  output end (high end of buffer — exclusive)
;   $24/$25  initially: input end (exclusive)
;            during decode: write pointer (grows UP from $20/$21)
;   $26      pass-selector bitmap; asl pops bits msb first
;   $27      expected XOR of all written bytes
;   $28/$29  unused / scratch
;   $2A      running XOR of written bytes (final check)
;   $2B/$2C  read pointer (set by $05A2 to $22/$23, then grows UP)
;   $2D      ring-buffer index 0..25 (top-of-input bytes)
;   $2E      saved SP for clean abort from inside a pass
;   $2F      unused
;   $30/$31  pass-internal: bit-counter / LZSS distance high /
;            negative iteration count (pass A) / etc.
;   $32      ReadBit bits-left counter / pass-internal counter
;   $33      ReadBit bit shift register / pass-internal value
;   $3F      pass-internal: escape value (B/C) or table size (A)
;
; The prologue PHA's the previous $20..$33 to the stack BEFORE
; loading the new struct, and pops them back at the end.  This makes
; the depacker re-entrant across stages (each stage loads a fresh
; struct via segments 4/9/14/19/22/25/28/31 then jumps here via
; INITAD).
;
; Border-flicker side-effect: WriteByte XORs bit 1 of the just-
; written byte with $02C8 (COLOR4 shadow, the background colour)
; and stamps it into COLBK ($D01A).  That's the characteristic
; left-edge flicker you see during decompression — it's literally
; a visual progress bar driven by the output byte stream.  On
; checksum failure ($054E) the loop `inx / bcc` hangs while
; spamming $D01A from X — a fast solid-rainbow error indicator.
;
; -----------------------------------------------------------------

	org $0519

; -----------------------------------------------------------------
; depacker entry point — INITAD is set to $0519 by segments
; 5/10/15/20/23/26/29/32, so DOS jumps here after each per-stage
; state struct has been loaded into $0500..$0507.
; -----------------------------------------------------------------
s02_L_0519
	ldx #$13              ; X = 19 → save 20 bytes ($20..$33)
s02_L_051B
	lda $20,x             ; save previous depacker state on stack
	pha
	lda $0500,x           ; load fresh state byte from staging buf
	sta $20,x
	dex
	bpl s02_L_051B        ; ...20 iterations
	; pass A
	jsr s02_L_05A2        ; rotate selector, set up sliding buf
	bcc s02_L_052E        ; bit was 0 → skip pass A
	jsr s02_L_05E5
s02_L_052E
	; pass B
	jsr s02_L_05A2
	bcc s02_L_0536
	jsr s02_L_0677
s02_L_0536
	; pass C
	jsr s02_L_05A2
	bcc s02_L_053E
	jsr s02_L_06C6
s02_L_053E
	; verify XOR checksum
	lda $2A               ; accumulated XOR of all written bytes
	eor $27               ; expected value from state struct
	bne s02_L_054E        ; mismatch → hang with rainbow flicker
	tax                   ; X = 0
s02_L_0545
	pla                   ; pop saved state in reverse
	sta $20,x
	inx
	cpx #$14
	bcc s02_L_0545
	rts                   ; clean exit back to DOS
s02_L_054E
	clc
s02_L_054F
	stx $D01A             ; rainbow loop on checksum failure —
	inx                   ; spam COLBK from X, never escape
	bcc s02_L_054F

; -----------------------------------------------------------------
; ReadByte — fetch next compressed byte
;   if ($2B/$2C) hasn't reached ($22/$23) → read at ($2B), bump up
;   else (source area exhausted) → read from ring buffer $0500..
;   if ring also exhausted → abort: restore SP to $2E and RTS,
;   which unwinds out of the current pass into the depacker main
;   so the next pass slot runs.
; -----------------------------------------------------------------
s02_L_0555
	lda $2B
	cmp $22
	bne s02_L_0570
	lda $2C
	cmp $23
	bne s02_L_0570        ; ($2B/2C) != ($22/23) → main path
	ldy $2D
	cpy #$19              ; ring index < 25? still bytes left
	bcc s02_L_056A
	ldx $2E               ; ring exhausted → abort pass
	txs                   ; SP := saved pre-pass SP; next RTS
	                      ; pops the caller of this pass.
s02_L_056A
	lda $0500,y           ; ring read (or aborting last byte)
	inc $2D
	rts
s02_L_0570
	ldy #$00
	lda ($2B),y           ; main read
	inc $2B
	bne s02_L_057A
	inc $2C
s02_L_057A
	rts

; -----------------------------------------------------------------
; WriteByte (A) — emit a decompressed byte
;   stores to ($24), bumps ($24), updates running XOR ($2A),
;   stamps a flicker colour into COLBK.  If ($24/25) hits the
;   output high water mark ($22/23) → checksum-fail path.
; -----------------------------------------------------------------
s02_L_057B
	tax                   ; X := byte value
	lda $24
	cmp $22
	bne s02_L_0588
	lda $25
	cmp $23
	beq s02_L_054E        ; would write past $22/23 → error
s02_L_0588
	txa
	ldy #$00
	sta ($24),y           ; *($24) := byte
	clc
	adc $2A               ; running checksum (additive not XOR —
	sta $2A               ; despite the comment above, depacker
	                      ; uses ADC; eor at $053F masks low8 to
	                      ; act like XOR via 2's-complement mod 256)
	txa
	and #$02              ; pick bit 1 of byte → 0 or 2
	eor $02C8             ; XOR with COLOR4 shadow (BG colour)
	sta $D01A             ; stamp into COLBK (border flicker)
	inc $24
	bne s02_L_05A1
	inc $25
s02_L_05A1
	rts

; -----------------------------------------------------------------
; $05A2 — pre-pass setup + selector consume.
;   asl $26: if next bit was 0, returns with C=0 (caller skips pass)
;   else copies input range ($20..$24) BACKWARDS into ($22..) and
;   into the ring buffer at $0500..$0518 (top 25 input bytes).
;   On exit ($24/25) == ($20/21), the ring holds 25 bytes,
;   ($2B/2C) holds the LOW end of the moved input (the read ptr
;   is set BELOW that, growing UP).  Carry is set on exit.
; -----------------------------------------------------------------
s02_L_05A2
	asl $26               ; pop msb of pass-selector into C
	bcc s02_L_05A1        ; bit was 0 → skip pass (carry = 0)
	lda #$19              ; ring index = 25
	sta $2D
	lda $22               ; ($2B/2C) := ($22/23) — top of buffer
	sta $2B
	lda $23
	sta $2C
	ldy #$00
	sty $2A               ; reset running checksum
s02_L_05B6
	lda $24               ; while ($24/25) > ($20/21)
	cmp $20
	bne s02_L_05C2
	lda $25
	cmp $21
	beq s02_L_05A1        ; reached low end → done (C=1 from cmp)
s02_L_05C2
	lda $24               ; pre-decrement ($24/25)
	bne s02_L_05C8
	dec $25
s02_L_05C8
	dec $24
	lda ($24),y           ; read source byte top-down
	ldx $2D
	beq s02_L_05D8        ; ring full → write to ($2B/2C) below
	dex                   ; else fill ring buffer (reverse order)
	sta $0500,x
	stx $2D
	bpl s02_L_05B6
s02_L_05D8
	ldx $2B               ; pre-decrement ($2B/2C)
	bne s02_L_05DE
	dec $2C
s02_L_05DE
	dec $2B
	sta ($2B),y           ; write byte just below current $2B/2C
	jmp s02_L_05B6

; -----------------------------------------------------------------
; PASS A — 2-bit tree decoder ($05E5)
;   Reads 3 header bytes:
;     $3F      = table size (n entries each in the 3 tables)
;     $30      = -count.lo  (so $30/$31 counts UP toward 0)
;     $31      = -count.hi
;   Builds two byte-tables $BD00[0..n-1] and $BE00[0..n-1] from the
;   source (via FillTable at $0664, which self-modifies the STA
;   $BD00 → $BE00 between calls).  Builds the third table at
;   $BF00 by reading 2 BITS per entry.  Then reads bit pairs from
;   the source; each pair selects a "level":
;     pair $3 → leaf, emit $BF00[index] (also self-modified to
;               $BE00 / $BD00 via $063C SMC)
;     pair $2 → emit $BE00[index]
;     pair $1 → emit $BD00[index]
;     pair $0 → recurse on the same level (next pair)
;   Loops $30/$31 times total iterations.
; -----------------------------------------------------------------
s02_L_05E5
	tsx
	stx $2E               ; save SP for clean abort
	jsr s02_L_0555
	sta $3F               ; $3F = table size
	jsr s02_L_0555
	eor #$FF              ; ones-complement
	sta $30               ; $30 = ~count_lo  (will INC up to zero)
	jsr s02_L_0555
	eor #$FF
	sta $31               ; $31 = ~count_hi
	jsr s02_L_0664        ; fill $BD00[0..$3F-1]
	inc s02_L_0670        ; SMC: change STA $BD00 → STA $BE00
	jsr s02_L_0664        ; fill $BE00[0..$3F-1]
	dec s02_L_0670        ; restore SMC back to $BD00
	ldx #$00
	stx $32               ; reset ReadBit state (bits-left=0)
s02_L_060B
	stx s02_L_061B        ; SMC: store X into the LDX #imm below
	                      ; (i.e. seed inner LDX with this counter)
	jsr s02_L_0653        ; read 1 bit → carry
	lda #$00
	rol                   ; bit → A.bit0
	pha                   ; save high bit
	jsr s02_L_0653        ; read 1 bit
	pla
	rol                   ; combined: A.bits[1:0] = 2 source bits
	ldx #$00              ; <-- $061B,$061C: operand patched above
	sta $BF00,x           ; $BF00[x] := 2-bit pair
	inx
	cpx $3F
	bne s02_L_060B
	dec $3F               ; $3F now = (n-1), used as start index
	bcs s02_L_062B
; --- main decode loop ----------------------------------------------
s02_L_0628
	jsr s02_L_057B        ; emit decoded byte (from A)
s02_L_062B
	inc $30
	bne s02_L_0633
	inc $31
	beq s02_L_0663        ; count reached 0 → done
s02_L_0633
	lda $3F               ; start at top index
s02_L_0635
	sta s02_L_063C        ; SMC: write current index into LDX #imm
	                      ; in the table lookups below
	jsr s02_L_0653        ; read 1 bit → C
	ldx #$00              ; <-- SMC'd by $063C — really LDX #idx
	lda $BF00,x           ; consult depth-0 (2-bit) table
	bcc s02_L_064B        ; bit 0 → look up $BD00 path
	lsr
	lsr                   ; A := pair >> 2 (unused high bits)
	lda $BE00,x           ; bit 1 path: $BE00 table
	bcc s02_L_0628        ; A.bit0 = 0 → emit this byte
	bcs s02_L_0635        ; A.bit0 = 1 → recurse deeper
s02_L_064B
	lsr
	lda $BD00,x           ; bit 0 path: $BD00 table
	bcc s02_L_0628
	bcs s02_L_0635

; -----------------------------------------------------------------
; $0653 — ReadBit.  Returns 1 bit in carry.
;   Refills bit-shifter $33 from ReadByte when $32 (bits-left) = 0.
; -----------------------------------------------------------------
s02_L_0653
	ldx $32
	bne s02_L_065E        ; bits-left > 0 → shift only
	jsr s02_L_0555        ; reload shifter from source
	sta $33
	ldx #$08              ; bits-left := 8
s02_L_065E
	dex
	stx $32
	asl $33                ; bit 7 → carry
s02_L_0663
	rts

; -----------------------------------------------------------------
; $0664 — FillTable.  Reads $3F bytes from source into $BD00[0..]
;   The "STA $BD00,x" instruction at $066D is SELF-MODIFIED by the
;   caller (via inc/dec of $0670) between calls to make the second
;   invocation fill $BE00 instead.
; -----------------------------------------------------------------
s02_L_0664
	ldx #$00
s02_L_0666
	stx s02_L_066D        ; SMC: seed inner LDX #imm with counter
	jsr s02_L_0555
	ldx #$00              ; <-- $066D operand is patched above
	sta $BD00,x           ; <-- $0670 is the HIGH byte of this addr
	inx
	cpx $3F
	bne s02_L_0666
	rts

; -----------------------------------------------------------------
; PASS B — LZSS-style ($0677)
;   Read $3F = escape value.  Then loop reading bytes:
;     b != esc       → emit b literally
;     b == esc       → match record:
;       read X
;       X = 0        → emit esc as literal
;       X.lo6  = length (1..63)
;       X.hi2  = distance.hi  (high 2 bits)
;       read d_lo
;       copy length bytes from ( $24/25 - (hi2*256 + d_lo) )
; -----------------------------------------------------------------
s02_L_0677
	tsx
	stx $2E               ; save SP for clean abort
	jsr s02_L_0555
	sta $3F               ; $3F = escape value
s02_L_067F
	jsr s02_L_0555
	cmp $3F
	beq s02_L_0690        ; escape → match record
	bne s02_L_068A
s02_L_0688
	lda $3F               ; literal-escape special case
s02_L_068A
	jsr s02_L_057B        ; emit literal
	jmp s02_L_067F
s02_L_0690
	jsr s02_L_0555
	tax
	beq s02_L_0688        ; X = 0 → emit literal escape value
	and #$3F
	sta $33               ; length (low 6 bits of X)
	txa
	rol
	rol
	rol                   ; X.hi2 rotated into A.lo2
	and #$03
	sta $31               ; distance high
	jsr s02_L_0555
	sta $30               ; distance low
	lda $24
	sec
	sbc $30
	sta $30               ; $30/$31 := ($24/25) - distance
	lda $25
	sbc $31
	sta $31
	ldy #$00
s02_L_06B6
	lda ($30),y           ; copy from match source
	sty $32
	jsr s02_L_057B
	ldy $32
	iny
	cpy $33
	bcc s02_L_06B6
	bcs s02_L_067F        ; done with this match, get next token

; -----------------------------------------------------------------
; PASS C — plain RLE ($06C6)
;   Read $3F = escape value.  Then loop reading bytes:
;     b != esc       → emit b literally
;     b == esc       → read count, value; emit value `count` times
;   No "0 means literal-escape" trick here.
; -----------------------------------------------------------------
s02_L_06C6
	tsx
	stx $2E               ; save SP for clean abort
	jsr s02_L_0555
	sta $3F               ; $3F = escape value
s02_L_06CE
	jsr s02_L_0555
	cmp $3F
	beq s02_L_06DB        ; escape → run
	jsr s02_L_057B        ; literal
	jmp s02_L_06CE
s02_L_06DB
	jsr s02_L_0555
	sta $32               ; count
	jsr s02_L_0555
	sta $33               ; value
s02_L_06E5
	lda $33
	jsr s02_L_057B
	dec $32
	bne s02_L_06E5
	beq s02_L_06CE        ; next token

; Labels that point inside an instruction's operand
; bytes (or otherwise weren't reached by pc).  Emitted
; as equates so cross-references resolve cleanly.
; (See the SMC notes in pass A and FillTable above — these
; labels name the operand BYTES that the code self-modifies.)
s02_L_061B = $061B        ; LDX #imm in pass-A bit-pair build loop
s02_L_063C = $063C        ; LDX #imm in pass-A decode loop
s02_L_066D = $066D        ; LDX #imm in FillTable
s02_L_0670 = $0670        ; high byte of STA $BD00,x in FillTable

; End of cartridge image.


; ---- segment 3: $4000-$452A (1323 bytes) ----
; STAGE-1 COMPRESSED PAYLOAD.  1323 bytes of depacker-format input
; (B + C passes, header byte at $4000 is the LZSS escape value $17).
; After the depacker runs (triggered by seg 5), output replaces this
; data in $4000..$4FFF and is then copied to $C000..$CFFF by seg 6.
; Final destination: $C000..$CFFF (4 KB) under the OS ROM.
	org $4000

s03_L_4000
	.byte $17,$04,$04,$FF,$00,$17,$10,$03,$4C,$00,$B2,$04,$08,$B3,$B4,$04
	.byte $11,$00,$B5,$B6,$04,$10,$00,$01,$02,$03,$01,$02,$03,$04,$04,$17
	.byte $04,$09,$04,$08,$00,$B5,$B6,$B5,$B6,$04,$45,$00,$31,$04,$2E,$00
	.byte $3C,$3D,$3E,$04,$12,$00,$84,$85,$00,$06,$07,$88,$09,$8A,$8A,$0B
	.byte $8C,$04,$0D,$00,$13,$12,$00,$0D,$0E,$84,$85,$17,$05,$15,$04,$04
	.byte $00,$17,$06,$18,$92,$12,$00,$43,$04,$04,$44,$C5,$C6,$C7,$44,$48
	.byte $17,$07,$2A,$04,$00,$0D,$0E,$04,$05,$00,$4B,$CC,$04,$04,$00,$84
	.byte $85,$B2,$04,$07,$B3,$B4,$00,$0F,$10,$11,$0F,$10,$11,$04,$04,$17
	.byte $04,$09,$00,$00,$86,$87,$04,$04,$00,$4B,$CC,$CB,$CC,$12,$04,$04
	.byte $00,$C9,$CA,$04,$14,$00,$12,$04,$10,$17,$07,$51,$84,$85,$17,$06
	.byte $08,$00,$BF,$C0,$C1,$C1,$C2,$BF,$49,$4A,$B7,$B8,$39,$3A,$3B,$17
	.byte $12,$90,$0C,$00,$54,$55,$04,$04,$00,$DE,$94,$95,$16,$97,$00,$94
	.byte $15,$AB,$97,$00,$98,$19,$1A,$9B,$9C,$9D,$00,$9E,$9F,$20,$04,$04
	.byte $21,$22,$17,$05,$0F,$17,$08,$04,$2C,$28,$DE,$A3,$A4,$9C,$9D,$17
	.byte $05,$1E,$94,$15,$16,$97,$17,$05,$22,$A8,$28,$DE,$43,$04,$08,$44
	.byte $48,$17,$05,$0D,$17,$04,$26,$A3,$A4,$98,$29,$2A,$9B,$DE,$DD,$CC
	.byte $17,$04,$4F,$9C,$9D,$43,$D7,$D8,$D9,$DA,$44,$44,$44,$48,$00,$25
	.byte $A6,$27,$25,$A6,$27,$98,$2D,$AE,$9B,$25,$A6,$27,$CD,$CE,$9E,$9F
	.byte $17,$04,$28,$DD,$CC,$DD,$CC,$28,$17,$04,$4D,$DB,$DC,$17,$0C,$6B
	.byte $17,$08,$04,$28,$17,$10,$11,$17,$05,$67,$9C,$9D,$17,$05,$07,$DE
	.byte $D6,$04,$04,$00,$D6,$5B,$5C,$CF,$D0,$51,$52,$53,$17,$2A,$C8,$04
	.byte $06,$00,$04,$CC,$2F,$04,$08,$00,$04,$26,$2F,$04,$06,$00,$30,$30
	.byte $00,$00,$30,$00,$17,$09,$05,$30,$30,$17,$04,$04,$04,$04,$17,$08
	.byte $0F,$17,$06,$04,$04,$0A,$17,$05,$17,$17,$04,$0D,$04,$04,$00,$04
	.byte $04,$30,$04,$0A,$00,$17,$05,$25,$17,$04,$1C,$04,$17,$04,$05,$05
	.byte $17,$06,$3D,$04,$0B,$17,$0A,$4B,$00,$30,$17,$08,$17,$17,$04,$0C
	.byte $17,$08,$2A,$17,$08,$53,$17,$0A,$04,$17,$11,$11,$17,$07,$63,$17
	.byte $04,$5F,$17,$08,$06,$0B,$17,$26,$A8,$00,$38,$00,$23,$00,$36,$00
	.byte $22,$00,$2E,$00,$2D,$00,$0C,$00,$0E,$00,$0F,$00,$80,$B3,$A8,$80
	.byte $04,$08,$00,$80,$B3,$80,$B0,$80,$A1,$80,$A3,$80,$A5,$80,$80,$80
	.byte $A2,$80,$A1,$80,$B2,$80,$00,$33,$00,$30,$00,$21,$00,$23,$00,$25
	.byte $00,$00,$00,$22,$00,$21,$00,$32,$00,$00,$33,$28,$00,$22,$00,$33
	.byte $00,$5C,$00,$36,$2F,$29,$23,$25,$00,$03,$A0,$11,$A9,$00,$18,$71
	.byte $4A,$88,$10,$FB,$69,$00,$49,$FF,$60,$04,$A4,$00,$04,$04,$18,$00
	.byte $18,$00,$00,$66,$66,$66,$04,$05,$00,$66,$FF,$66,$66,$FF,$66,$00
	.byte $18,$3E,$60,$3C,$06,$7C,$17,$04,$16,$6C,$18,$30,$66,$46,$00,$1C
	.byte $36,$1C,$38,$6F,$66,$3B,$00,$00,$18,$18,$18,$04,$05,$00,$0E,$1C
	.byte $18,$18,$1C,$0E,$00,$00,$70,$38,$18,$18,$38,$70,$00,$00,$66,$3C
	.byte $FF,$3C,$66,$00,$17,$04,$1E,$7E,$18,$18,$04,$07,$00,$18,$18,$17
	.byte $04,$BB,$7E,$04,$09,$00,$18,$18,$00,$00,$06,$0C,$18,$30,$60,$40
	.byte $00,$00,$3C,$66,$6E,$76,$66,$3C,$00,$00,$18,$38,$18,$18,$18,$7E
	.byte $17,$04,$10,$0C,$18,$30,$7E,$00,$00,$7E,$0C,$18,$0C,$17,$04,$18
	.byte $0C,$1C,$3C,$6C,$7E,$0C,$00,$00,$7E,$60,$7C,$06,$17,$04,$10,$3C
	.byte $60,$7C,$66,$17,$04,$08,$7E,$17,$04,$41,$30,$17,$04,$30,$3C,$17
	.byte $05,$10,$3C,$66,$3E,$06,$0C,$38,$17,$05,$6F,$17,$05,$60,$17,$06
	.byte $08,$30,$17,$04,$26,$18,$0C,$06,$17,$04,$79,$17,$05,$03,$60,$30
	.byte $18,$17,$04,$79,$17,$06,$68,$17,$04,$E2,$3C,$66,$6E,$6E,$60,$3E
	.byte $00,$00,$18,$3C,$66,$66,$7E,$66,$00,$00,$7C,$66,$7C,$66,$66,$7C
	.byte $17,$04,$18,$60,$60,$17,$04,$58,$78,$6C,$66,$66,$6C,$78,$17,$05
	.byte $80,$60,$60,$17,$04,$44,$17,$04,$08,$60,$00,$00,$3E,$60,$60,$6E
	.byte $66,$3E,$17,$44,$22,$7E,$66,$66,$66,$17,$04,$D8,$04,$17,$04,$BF
	.byte $04,$04,$17,$05,$A6,$66,$6C,$78,$78,$6C,$66,$17,$84,$31,$17,$04
	.byte $34,$63,$77,$7F,$6B,$63,$63,$00,$00,$66,$76,$7E,$7E,$6E,$66,$00
	.byte $00,$3C,$04,$04,$17,$04,$25,$17,$04,$69,$17,$04,$4B,$3C,$66,$66
	.byte $66,$6C,$36,$17,$06,$10,$17,$04,$35,$3C,$60,$3C,$06,$06,$17,$04
	.byte $E3,$04,$05,$18,$17,$04,$43,$66,$17,$05,$58,$66,$3C,$18,$00,$00
	.byte $63,$63,$6B,$7F,$77,$17,$04,$4A,$66,$3C,$3C,$17,$04,$76,$66,$66
	.byte $3C,$18,$17,$04,$EE,$7E,$17,$04,$D5,$7E,$00,$00,$1E,$04,$04,$18
	.byte $1E,$00,$00,$40,$17,$04,$E7,$06,$00,$00,$78,$04,$04,$18,$78,$00
	.byte $00,$08,$1C,$36,$63,$04,$09,$00,$FF,$00,$0C,$18,$3C,$06,$3E,$66
	.byte $3E,$00,$30,$18,$17,$44,$DA,$3E,$00,$36,$6C,$00,$76,$76,$7E,$6E
	.byte $00,$0C,$18,$17,$04,$D7,$7E,$00,$17,$04,$7C,$60,$3C,$18,$30,$3C
	.byte $66,$17,$04,$95,$3C,$17,$04,$28,$17,$08,$08,$38,$18,$18,$3C,$00
	.byte $1C,$30,$30,$78,$30,$17,$44,$9E,$66,$17,$06,$10,$00,$66,$17,$07
	.byte $48,$00,$17,$06,$58,$17,$05,$37,$66,$3C,$00,$0C,$17,$07,$60,$0C
	.byte $17,$07,$40,$17,$06,$19,$3C,$00,$66,$17,$04,$C8,$7E,$00,$3C,$66
	.byte $1C,$17,$05,$2F,$3C,$17,$07,$3F,$3C,$17,$07,$4F,$0C,$18,$3C,$66
	.byte $7E,$60,$17,$04,$6F,$17,$06,$08,$36,$6C,$17,$44,$14,$66,$00,$3C
	.byte $C3,$17,$06,$10,$18,$17,$07,$67,$30,$17,$07,$C7,$18,$17,$44,$B6
	.byte $7E,$66,$00,$78,$60,$78,$60,$7E,$17,$04,$F8,$18,$3C,$7E,$17,$45
	.byte $0F,$17,$84,$4B,$17,$44,$2F,$18,$30,$7E,$30,$17,$85,$0C,$0C,$7E
	.byte $0C,$17,$04,$0F,$00,$17,$45,$52,$17,$07,$46,$00,$60,$17,$84,$4B
	.byte $7C,$17,$06,$F5,$60,$3C,$00,$00,$06,$06,$3E,$17,$04,$8E,$17,$44
	.byte $91,$17,$04,$6E,$00,$0E,$18,$3E,$17,$05,$4E,$00,$17,$04,$17,$06
	.byte $7C,$17,$06,$30,$66,$17,$04,$47,$17,$06,$FD,$06,$17,$44,$EE,$3C
	.byte $00,$60,$60,$6C,$17,$45,$EC,$38,$04,$04,$17,$04,$16,$00,$66,$7F
	.byte $7F,$6B,$63,$00,$00,$00,$7C,$04,$04,$17,$84,$FF,$17,$46,$12,$17
	.byte $4A,$EE,$17,$05,$4D,$06,$17,$04,$10,$17,$85,$48,$00,$17,$C5,$55
	.byte $00,$00,$17,$C4,$25,$18,$0E,$00,$17,$45,$EA,$17,$04,$84,$17,$04
	.byte $36,$17,$04,$7C,$63,$6B,$7F,$3E,$36,$17,$04,$10,$3C,$18,$17,$C5
	.byte $4E,$17,$44,$31,$0C,$17,$84,$90,$17,$C5,$27,$66,$66,$17,$46,$02
	.byte $04,$08,$18,$00,$7E,$78,$7C,$6E,$66,$06,$00,$08,$18,$38,$78,$38
	.byte $18,$08,$00,$10,$18,$1C,$1E,$1C,$18,$10,$00

; End of cartridge image.


; ---- segment 4: $0500-$0507 (8 bytes) ----
; STAGE 1 depacker config — loaded into $20..$27 by the prologue at
; $0519.  Decoded:
;   $20/$21 = $4000   input start  (= where seg 3 was loaded)
;   $22/$23 = $5000   output end   (output grows DOWN from here,
;                                   so decompressed data ends up
;                                   in $4000..$4FFF)
;   $24/$25 = $452B   input end (= seg 3 size + start)
;   $26     = $60     pass-selector %011_xxxxx → B + C run
;                                   (A skipped: bit 7 = 0)
;   $27     = $17     expected sum of decompressed bytes (mod 256)
; Note: byte $0500 is a leading $00 (rendered as `brk` by disasm);
; the depacker just stores it into $20 which is then overwritten
; by the $4000 low byte for the next call — so it's effectively
; padding to keep the struct aligned to $0501 for fields used by
; the prologue.  (Actually the prologue copies $0500..$0513 (20
; bytes) into $20..$33; $0500..$0507 are the 8 fields, the rest
; are scratch / left untouched by the new struct.)
	org $0500

s04_L_0500
	brk
	.byte $40,$00,$50,$2B,$45,$60,$17

; End of cartridge image.


; ---- segment 5: $02E2-$02E3 (2 bytes) ----
; Trigger STAGE-1 decompression: DOS will jump through INITAD as
; soon as this segment finishes loading → runs the depacker at
; $0519 with the struct just loaded above.
	org $02E2
	.word $0519 ; INITAD

; ---- segment 6: $BD00-$BD35 (54 bytes) ----
; STAGE-1 bank-swap stub.  After the depacker writes 4 KB of
; decompressed data to $4000..$4FFF, this stub copies that data
; into the RAM hidden under the OS ROM at $C000..$CFFF.
;
; Procedure:
;   - SEI + DMACTL=0 + NMIEN=0   :: silence both ANTIC DMA and
;     the NMI source so the OS won't tick a DLI/VBI while RAM is
;     unmapped (which would crash without the OS at $C000..).
;   - PORTB ($D301) := $FE       :: bit 0 cleared → OS ROM mapped
;     OUT, underlying RAM exposed at $C000..$FFFF.
;   - Self-modifying copy loop: 4 KB ($10 pages of 256 bytes) from
;     $4000 → $C000.  After each 256-byte page, INC the two high
;     bytes of the LDA $4000,x and STA $C000,x operands at $BD16
;     and $BD19 so the next iteration bumps to $4100→$C100, etc.
;   - PORTB restored (re-mapping the OS in), NMIEN := $40 (re-
;     enable VBI), CLI, RTS back to DOS for the next segment.
;
; Y serves as the page counter ($10 = 16 pages = 4 KB).
;
; Segments 11 and 16 are STRUCTURALLY identical to this stub but
; with different LDA src / STA dst / Y count tuned to their
; respective stage sizes (see their headers).
	org $BD00

s06_L_BD00
	ldx #$00
	sei                   ; block IRQ — OS won't survive ROM unmap
	stx $D40E             ; NMIEN := 0 (turn off DLI + VBI)
	stx $D400             ; DMACTL := 0 (kill ANTIC DMA)
	lda $D301             ; save PORTB
	pha
	lda #$FE              ; PORTB.bit0 = 0 → OS ROM out, RAM in
	sta $D301
	ldy #$10              ; copy 16 pages = 4 KB
s06_L_BD14
	lda $4000,x           ; <-- $BD15/$BD16: src high byte SMC'd
	sta $C000,x           ; <-- $BD18/$BD19: dst high byte SMC'd
	inx
	bne s06_L_BD24
	inc s06_L_BD16        ; next page: $41xx → $42xx → ...
	inc s06_L_BD19        ;          $C1xx → $C2xx → ...
	dey
s06_L_BD24
	cpx #$00
	bne s06_L_BD14
	tya
	bne s06_L_BD14
	pla
	sta $D301             ; restore PORTB (OS ROM back in)
	lda #$40              ; NMIEN := $40 (re-enable VBI only)
	sta $D40E
	cli
	rts

; Labels that point inside an instruction's operand
; bytes (or otherwise weren't reached by pc).  Emitted
; as equates so cross-references resolve cleanly.
s06_L_BD16 = $BD16        ; LDA high-byte SMC target
s06_L_BD19 = $BD19        ; STA high-byte SMC target

; End of cartridge image.


; ---- segment 7: $02E2-$02E3 (2 bytes) ----
; Trigger STAGE-1 bank swap: after this 2-byte segment finishes
; loading, DOS jumps to $BD00, which runs the stub above.
	org $02E2
	.word $BD00 ; INITAD

; ---- segment 8: $5800-$64C5 (3270 bytes) ----
; STAGE-2 COMPRESSED PAYLOAD.  3270 bytes, B + C passes, LZSS
; escape byte $52 at the head.  Depacker (seg 10) decompresses
; into $5800..$67FF (4 KB), then seg 11 copies to $D800..$E7FF.
	org $5800

s08_L_5800
	.byte $52,$35,$35,$09,$00,$3E,$FA,$E9,$A5,$94,$58,$68,$00,$BE,$FA,$E9
	.byte $A4,$94,$5A,$6B,$52,$05,$10,$96,$52,$08,$10,$52,$0B,$18,$52,$0C
	.byte $20,$52,$04,$18,$BC,$F8,$E8,$52,$06,$10,$3A,$29,$05,$06,$0A,$0B
	.byte $52,$04,$20,$35,$05,$52,$05,$16,$96,$5A,$6B,$52,$06,$1E,$52,$05
	.byte $26,$E9,$A5,$52,$07,$10,$52,$05,$08,$52,$0D,$5E,$5A,$6B,$00,$3C
	.byte $52,$07,$46,$52,$0D,$5E,$52,$06,$10,$52,$05,$56,$52,$08,$48,$BE
	.byte $FA,$E9,$A5,$00,$00,$03,$52,$0B,$58,$52,$04,$38,$52,$07,$10,$52
	.byte $06,$30,$A5,$00,$5A,$6B,$35,$06,$00,$1A,$2B,$00,$00,$3A,$29,$25
	.byte $16,$58,$6C,$00,$3E,$FA,$E0,$81,$86,$48,$48,$00,$0E,$3A,$29,$25
	.byte $52,$04,$4D,$52,$04,$5D,$00,$1A,$52,$05,$65,$52,$04,$35,$AF,$52
	.byte $06,$E3,$00,$AF,$BE,$52,$05,$9D,$00,$AC,$BC,$52,$04,$9D,$1A,$00
	.byte $AC,$52,$06,$AD,$52,$09,$18,$52,$04,$08,$52,$04,$28,$AC,$52,$05
	.byte $CD,$1A,$52,$07,$10,$54,$00,$0F,$0E,$0A,$09,$25,$16,$1A,$00,$00
	.byte $00,$52,$04,$28,$16,$00,$AF,$BE,$FA,$52,$0B,$28,$52,$04,$50,$52
	.byte $06,$38,$AF,$52,$07,$08,$52,$09,$40,$52,$08,$18,$3E,$35,$06,$52
	.byte $04,$35,$52,$44,$50,$00,$AF,$3E,$00,$52,$05,$1D,$52,$04,$55,$05
	.byte $06,$0A,$52,$09,$2D,$03,$0E,$0A,$29,$25,$52,$05,$A5,$52,$06,$28
	.byte $03,$52,$07,$8D,$52,$08,$28,$AF,$BE,$52,$06,$6D,$2F,$3E,$35,$08
	.byte $52,$05,$F8,$00,$00,$8C,$8C,$CA,$C1,$A0,$52,$07,$4B,$52,$04,$A0
	.byte $52,$09,$23,$00,$00,$E8,$52,$04,$53,$00,$90,$58,$68,$AC,$3C,$38
	.byte $28,$52,$04,$08,$2C,$3C,$F8,$E0,$52,$05,$10,$35,$04,$52,$06,$0F
	.byte $38,$28,$00,$52,$44,$60,$00,$F0,$E0,$52,$09,$08,$90,$58,$68,$35
	.byte $05,$00,$14,$18,$28,$2C,$3C,$F8,$E8,$00,$90,$50,$60,$80,$80,$C0
	.byte $C0,$52,$04,$1E,$52,$05,$2E,$14,$18,$68,$AC,$B0,$F0,$C0,$35,$09
	.byte $52,$05,$0A,$BC,$F8,$E8,$52,$0A,$2A,$52,$0F,$67,$52,$0B,$18,$52
	.byte $09,$77,$00,$F0,$E8,$52,$04,$4A,$52,$05,$52,$52,$05,$20,$52,$06
	.byte $80,$AC,$BC,$52,$08,$30,$52,$05,$62,$52,$04,$38,$52,$07,$20,$F8
	.byte $52,$05,$30,$AC,$3C,$F8,$E8,$35,$06,$00,$F0,$E0,$35,$09,$00,$90
	.byte $58,$28,$0C,$8C,$C8,$08,$00,$80,$40,$40,$52,$05,$47,$52,$05,$77
	.byte $52,$09,$67,$52,$85,$2F,$2C,$3C,$38,$00,$A0,$94,$18,$28,$AC,$BC
	.byte $F0,$35,$04,$00,$68,$AC,$BC,$F0,$00,$24,$14,$52,$05,$0F,$00,$A0
	.byte $90,$00,$52,$44,$6C,$00,$A0,$90,$35,$06,$00,$A4,$52,$06,$24,$52
	.byte $05,$08,$52,$04,$34,$80,$80,$40,$40,$A0,$B0,$52,$0A,$2D,$80,$90
	.byte $50,$52,$04,$D3,$52,$06,$44,$F8,$52,$05,$17,$52,$04,$27,$52,$08
	.byte $63,$24,$14,$52,$04,$BA,$F0,$00,$A0,$35,$07,$52,$09,$43,$A0,$80
	.byte $40,$60,$A0,$BC,$F8,$52,$04,$10,$52,$05,$1C,$52,$04,$53,$80,$80
	.byte $C0,$52,$04,$3C,$52,$06,$2C,$80,$40,$35,$05,$52,$05,$42,$AC,$52
	.byte $04,$71,$52,$0B,$79,$52,$04,$26,$A4,$94,$52,$06,$6A,$A0,$90,$35
	.byte $0E,$00,$04,$84,$48,$08,$2C,$52,$07,$43,$52,$04,$96,$A4,$90,$52
	.byte $06,$1D,$A2,$00,$86,$DA,$A2,$04,$A5,$D4,$F0,$2E,$A5,$D5,$D0,$1A
	.byte $A0,$00,$B9,$D6,$00,$99,$D5,$00,$C8,$C0,$05,$90,$F5,$C6,$D4,$CA
	.byte $D0,$EA,$A5,$D5,$D0,$04,$85,$D4,$18,$60,$A5,$D4,$29,$7F,$C9,$71
	.byte $90,$01,$60,$C9,$0F,$B0,$03,$20,$44,$DA,$18,$60,$A2,$D4,$D0,$02
	.byte $A2,$E0,$86,$F9,$85,$F7,$85,$F8,$A0,$04,$B5,$04,$95,$05,$CA,$88
	.byte $D0,$F8,$A9,$00,$95,$05,$A6,$F9,$C6,$F7,$D0,$EC,$B5,$00,$18,$65
	.byte $F8,$95,$00,$60,$A2,$0A,$B5,$D4,$95,$D5,$CA,$10,$F9,$A9,$00,$85
	.byte $D4,$60,$85,$F7,$A2,$00,$A0,$00,$20,$93,$DC,$38,$E9,$01,$85,$F7
	.byte $B5,$D5,$35,$04,$4A,$20,$9D,$DC,$B5,$D5,$29,$0F,$20,$9D,$DC,$E8
	.byte $E0,$05,$90,$E3,$A5,$F7,$D0,$05,$A9,$2E,$20,$9F,$DC,$60,$09,$30
	.byte $99,$80,$05,$C8,$60,$A2,$0A,$BD,$80,$05,$C9,$2E,$F0,$07,$C9,$30
	.byte $D0,$07,$CA,$D0,$F2,$CA,$BD,$80,$05,$60,$20,$EB,$DB,$A5,$EC,$29
	.byte $0F,$60,$38,$A5,$F3,$E9,$01,$85,$F3,$A5,$F4,$E9,$00,$85,$F4,$60
	.byte $A5,$D4,$45,$E0,$29,$80,$85,$EE,$06,$E0,$46,$E0,$52,$04,$B2,$60
	.byte $05,$EE,$85,$ED,$52,$04,$78,$85,$E0,$20,$28,$DD,$20,$E7,$52,$05
	.byte $34,$85,$E6,$A9,$05,$85,$F5,$20,$34,$DD,$20,$44,$DA,$60,$A2,$D9
	.byte $D0,$06,$A2,$D9,$D0,$08,$A2,$DF,$A0,$E5,$D0,$04,$A2,$DF,$A0,$EB
	.byte $A9,$05,$85,$F7,$18,$F8,$B5,$00,$79,$00,$00,$95,$00,$CA,$88,$C6
	.byte $F7,$10,$F3,$D8,$60,$A0,$05,$B9,$E0,$00,$99,$E6,$00,$88,$10,$F7
	.byte $52,$04,$0C,$D4,$00,$99,$DA,$52,$05,$0C,$86,$FE,$84,$FF,$85,$EF
	.byte $A2,$E0,$A0,$05,$20,$A7,$DD,$20,$B6,$DD,$A6,$FE,$A4,$FF,$20,$89
	.byte $DD,$C6,$EF,$F0,$2D,$20,$DB,$DA,$B0,$28,$18,$A5,$FE,$69,$06,$85
	.byte $FE,$90,$06,$A5,$FF,$69,$00,$85,$FF,$52,$05,$1F,$98,$DD,$20,$66
	.byte $DA,$B0,$0D,$C6,$EF,$F0,$09,$52,$05,$39,$98,$DD,$30,$D3,$60,$86
	.byte $FC,$84,$FD,$A0,$05,$B1,$FC,$99,$D4,$00,$88,$10,$F8,$52,$0A,$0F
	.byte $E0,$52,$0B,$0F,$B9,$D4,$00,$91,$FC,$52,$04,$0F,$A2,$05,$B5,$D4
	.byte $95,$E0,$CA,$10,$F9,$60,$A2,$89,$A0,$DE,$52,$04,$51,$DB,$DA,$B0
	.byte $7F,$A9,$00,$85,$F1,$A5,$D4,$85,$F0,$29,$7F,$85,$D4,$38,$E9,$40
	.byte $30,$26,$C9,$04,$10,$6A,$A2,$E6,$52,$06,$9B,$D2,$D9,$A5,$D4,$85
	.byte $F1,$A5,$D5,$D0,$58,$20,$AA,$D9,$20,$B6,$DD,$52,$05,$18,$89,$DD
	.byte $20,$60,$DA,$A9,$0A,$A2,$4D,$A0,$DE,$20,$40,$52,$04,$BF,$20,$DB
	.byte $DA,$A5,$F1,$F0,$23,$18,$6A,$85,$E0,$A9,$01,$90,$02,$A9,$10,$85
	.byte $E1,$A2,$04,$A9,$00,$95,$E2,$CA,$10,$FB,$A5,$E0,$18,$69,$40,$B0
	.byte $19,$30,$17,$85,$E0,$52,$04,$27,$F0,$10,$0D,$52,$04,$47,$8F,$A0
	.byte $DE,$52,$04,$47,$28,$DB,$60,$38,$60,$3D,$17,$94,$19,$00,$00,$3D
	.byte $57,$33,$05,$00,$00,$3E,$05,$54,$76,$62,$00,$3E,$32,$19,$62,$27
	.byte $00,$3F,$01,$68,$60,$30,$36,$3F,$07,$32,$03,$27,$41,$3F,$25,$43
	.byte $34,$56,$75,$3F,$66,$27,$37,$30,$50,$40,$01,$15,$12,$92,$55,$3F
	.byte $35,$05,$99,$3F,$43,$42,$94,$48,$19,$40,$01,$35,$04,$00,$52,$44
	.byte $52,$52,$47,$50,$52,$4A,$2E,$52,$07,$C6,$52,$05,$18,$89,$52,$09
	.byte $18,$60,$52,$06,$18,$98,$52,$05,$7F,$A9,$01,$D0,$02,$A9,$00,$85
	.byte $F0,$A5,$D4,$F0,$05,$30,$03,$4C,$F6,$DF,$38,$60,$E9,$40,$0A,$52
	.byte $04,$F3,$29,$F0,$D0,$04,$A9,$01,$D0,$04,$E6,$F1,$52,$0D,$D0,$20
	.byte $28,$DB,$A2,$66,$A0,$DF,$20,$95,$DE,$52,$48,$24,$52,$45,$00,$A9
	.byte $0A,$A2,$72,$A0,$DF,$20,$40,$52,$46,$22,$52,$45,$5B,$A2,$6C,$A0
	.byte $DF,$52,$06,$88,$20,$B6,$DD,$A9,$00,$85,$D5,$A5,$F1,$85,$D4,$10
	.byte $07,$49,$FF,$18,$69,$01,$85,$D4,$20,$AA,$D9,$24,$F1,$10,$06,$A9
	.byte $80,$05,$D4,$85,$D4,$20,$66,$DA,$A5,$F0,$F0,$0A,$52,$48,$97,$28
	.byte $DB,$18,$60,$40,$03,$16,$22,$77,$66,$3F,$50,$35,$04,$00,$3F,$49
	.byte $15,$57,$11,$08,$BF,$51,$70,$49,$47,$08,$3F,$39,$20,$57,$61,$95
	.byte $BF,$04,$39,$63,$03,$55,$3F,$10,$09,$30,$12,$64,$3F,$09,$39,$08
	.byte $04,$60,$3F,$12,$42,$58,$47,$42,$3F,$17,$37,$12,$06,$08,$3F,$28
	.byte $95,$29,$71,$17,$3F,$86,$85,$88,$96,$44,$3E,$16,$05,$44,$49,$00
	.byte $BE,$95,$68,$38,$45,$00,$3F,$02,$68,$79,$94,$16,$BF,$04,$92,$78
	.byte $90,$80,$3F,$07,$03,$15,$20,$00,$BF,$08,$92,$29,$12,$44,$3F,$11
	.byte $08,$40,$09,$11,$BF,$14,$28,$31,$56,$04,$3F,$19,$99,$98,$77,$44
	.byte $BF,$33,$33,$33,$31,$13,$52,$45,$63,$78,$53,$98,$16,$34,$A5,$D4
	.byte $85,$E0,$38,$4C,$E0,$DE,$35,$0B,$00,$35,$04,$18,$00,$18,$00,$00
	.byte $66,$66,$66,$35,$05,$00,$66,$FF,$66,$66,$FF,$66,$00,$18,$3E,$60
	.byte $3C,$06,$7C,$52,$04,$16,$6C,$18,$30,$66,$46,$00,$1C,$36,$1C,$38
	.byte $6F,$66,$3B,$00,$00,$18,$18,$18,$35,$05,$00,$0E,$1C,$18,$18,$1C
	.byte $0E,$00,$00,$70,$38,$18,$18,$38,$70,$00,$00,$66,$3C,$FF,$3C,$66
	.byte $00,$52,$04,$1E,$7E,$18,$18,$35,$07,$00,$18,$18,$30,$00,$00,$00
	.byte $7E,$35,$09,$00,$18,$18,$00,$00,$06,$0C,$18,$30,$60,$40,$00,$00
	.byte $3C,$66,$6E,$76,$66,$3C,$00,$00,$18,$38,$18,$18,$18,$7E,$52,$04
	.byte $10,$0C,$18,$30,$7E,$00,$00,$7E,$0C,$18,$0C,$52,$04,$18,$0C,$1C
	.byte $3C,$6C,$7E,$0C,$00,$00,$7E,$60,$7C,$06,$52,$04,$10,$3C,$60,$7C
	.byte $66,$52,$04,$08,$7E,$52,$04,$41,$30,$52,$04,$30,$3C,$52,$05,$10
	.byte $3C,$66,$3E,$06,$0C,$38,$52,$05,$6F,$52,$05,$60,$52,$06,$08,$30
	.byte $52,$04,$26,$18,$0C,$06,$52,$04,$79,$52,$05,$03,$60,$30,$18,$52
	.byte $04,$79,$52,$06,$68,$52,$04,$E2,$3C,$66,$6E,$6E,$60,$3E,$00,$00
	.byte $18,$3C,$66,$66,$7E,$66,$00,$00,$7C,$66,$7C,$66,$66,$7C,$52,$04
	.byte $18,$60,$60,$52,$04,$58,$78,$6C,$66,$66,$6C,$78,$52,$05,$80,$60
	.byte $60,$52,$04,$44,$52,$04,$08,$60,$00,$00,$3E,$60,$60,$6E,$66,$3E
	.byte $52,$44,$22,$7E,$66,$66,$66,$52,$04,$D8,$04,$52,$04,$BF,$35,$04
	.byte $52,$05,$A6,$66,$6C,$78,$78,$6C,$66,$00,$00,$35,$05,$52,$04,$34
	.byte $63,$77,$7F,$6B,$63,$63,$00,$00,$66,$76,$7E,$7E,$6E,$66,$00,$00
	.byte $3C,$35,$04,$52,$04,$25,$52,$04,$69,$52,$04,$4B,$3C,$66,$66,$66
	.byte $6C,$36,$52,$06,$10,$52,$04,$35,$3C,$60,$3C,$06,$06,$52,$04,$E3
	.byte $35,$05,$18,$52,$04,$43,$66,$52,$05,$58,$66,$3C,$18,$00,$00,$63
	.byte $63,$6B,$7F,$77,$52,$04,$4A,$66,$3C,$3C,$52,$04,$76,$66,$66,$3C
	.byte $18,$52,$04,$EE,$7E,$52,$04,$D5,$7E,$00,$00,$1E,$35,$04,$18,$1E
	.byte $00,$00,$40,$52,$04,$E7,$06,$00,$00,$78,$35,$04,$18,$78,$00,$00
	.byte $08,$1C,$36,$63,$35,$09,$00,$FF,$00,$00,$36,$7F,$7F,$3E,$1C,$08
	.byte $52,$44,$B1,$1F,$1F,$52,$44,$B6,$08,$03,$18,$18,$18,$F8,$F8,$52
	.byte $45,$2F,$18,$F8,$F8,$52,$05,$4C,$00,$52,$05,$08,$03,$07,$0E,$1C
	.byte $38,$70,$E0,$C0,$C0,$E0,$70,$38,$1C,$0E,$07,$03,$01,$03,$07,$0F
	.byte $1F,$3F,$7F,$FF,$35,$04,$00,$35,$04,$0F,$80,$C0,$E0,$F0,$F8,$FC
	.byte $FE,$FF,$35,$04,$0F,$52,$05,$11,$F0,$35,$04,$00,$FF,$FF,$35,$0C
	.byte $52,$04,$05,$52,$05,$10,$00,$1C,$1C,$77,$77,$08,$1C,$35,$04,$00
	.byte $52,$05,$69,$00,$00,$00,$FF,$FF,$52,$06,$66,$FF,$FF,$52,$05,$10
	.byte $3C,$7E,$7E,$7E,$3C,$35,$05,$00,$35,$04,$FF,$35,$08,$C0,$52,$05
	.byte $20,$35,$06,$18,$52,$05,$25,$35,$08,$F0,$52,$05,$A1,$00,$00,$00
	.byte $78,$60,$78,$60,$7E,$52,$04,$D2,$18,$3C,$7E,$52,$05,$37,$52,$84
	.byte $25,$52,$44,$09,$18,$30,$7E,$30,$52,$45,$E6,$0C,$7E,$0C,$52,$05
	.byte $08,$3C,$7E,$52,$05,$18,$00,$3C,$06,$3E,$52,$44,$97,$60,$52,$84
	.byte $27,$7C,$52,$04,$10,$60,$60,$60,$3C,$00,$00,$06,$06,$3E,$66,$52
	.byte $04,$18,$00,$3C,$66,$7E,$52,$04,$10,$0E,$18,$3E,$52,$06,$97,$52
	.byte $04,$17,$06,$7C,$52,$06,$30,$66,$00,$00,$18,$00,$38,$18,$18,$52
	.byte $04,$30,$52,$44,$CA,$3C,$00,$60,$60,$6C,$52,$45,$C8,$38,$35,$04
	.byte $52,$04,$16,$00,$66,$7F,$7F,$6B,$63,$00,$00,$00,$7C,$35,$04,$52
	.byte $84,$DB,$52,$44,$BA,$52,$04,$17,$52,$48,$CA,$52,$05,$4D,$06,$52
	.byte $04,$10,$52,$85,$24,$00,$52,$C5,$31,$00,$00,$52,$C4,$01,$18,$0E
	.byte $52,$04,$DA,$04,$52,$05,$84,$52,$04,$36,$52,$04,$7C,$63,$6B,$7F
	.byte $3E,$36,$52,$04,$10,$3C,$18,$52,$C5,$2A,$66,$66,$66,$3E,$0C,$52
	.byte $84,$6C,$52,$C6,$03,$52,$04,$D4,$18,$3C,$00,$35,$08,$18,$00,$7E
	.byte $78,$7C,$6E,$66,$06,$00,$08,$18,$38,$78,$38,$18,$08,$00,$10,$18
	.byte $1C,$1E,$1C,$18,$10,$00,$93,$EF,$2D,$F2,$49,$F2,$AF,$F2,$1D,$F2
	.byte $2C,$F2,$4C,$6E,$EF,$00,$8D,$EF,$2D,$F2,$7F,$F1,$A3,$F1,$1D,$F2
	.byte $AE,$F9,$52,$04,$10,$1D,$F2,$1D,$F2,$FC,$F2,$2C,$52,$09,$20,$C1
	.byte $FE,$06,$FF,$C0,$FE,$CA,$FE,$A2,$FE,$C0,$FE,$4C,$99,$FE,$00,$E5
	.byte $FC,$CE,$FD,$79,$FD,$B3,$FD,$CB,$FD,$E4,$FC,$4C,$DB,$FC,$00,$4C
	.byte $A3,$C6,$4C,$B3,$C6,$4C,$DF,$E4,$4C,$33,$C9,$4C,$72,$C2,$4C,$E2
	.byte $C0,$4C,$8A,$C2,$4C,$5C,$E9,$4C,$17,$EC,$4C,$0C,$C0,$4C,$C1,$E4
	.byte $4C,$23,$F2,$4C,$90,$C2,$4C,$C8,$C2,$4C,$8D,$FD,$4C,$F7,$FC,$52
	.byte $04,$0F,$00,$50,$4C,$BC,$EE,$4C,$15,$E9,$4C,$98,$E8,$90,$C9,$95
	.byte $C9,$9A,$C9,$9F,$C9,$A4,$C9,$A9,$C9,$4C,$0C,$C9,$35,$22,$00,$60
	.byte $A2,$00,$A9,$FF,$9D,$40,$03,$A9,$DB,$9D,$46,$03,$A9,$E4,$9D,$47
	.byte $03,$8A,$18,$69,$10,$AA,$C9,$80,$90,$E8,$60,$A0,$85,$60,$85,$2F
	.byte $86,$2E,$8A,$29,$0F,$D0,$04,$E0,$80,$90,$05,$A0,$86,$4C,$70,$E6
	.byte $A0,$00,$BD,$40,$03,$99,$20,$00,$E8,$C8,$C0,$0C,$90,$F4,$A5,$20
	.byte $C9,$7F,$D0,$15,$A5,$22,$C9,$0C,$F0,$71,$AD,$E9,$02,$D0,$05,$A0
	.byte $82,$4C,$70,$E6,$20,$29,$CA,$30,$F8,$A0,$84,$A5,$22,$C9,$03,$90
	.byte $25,$A8,$C0,$0E,$90,$02,$A0,$0E,$84,$17,$B9,$2A,$E7,$F0,$0F,$C9
	.byte $02,$F0,$48,$C9,$08,$B0,$5F,$C9,$04,$F0,$76,$4C,$1E,$E6,$A5,$20
	.byte $C9,$FF,$F0,$05,$A0,$81,$4C,$70,$E6,$52,$04,$3F,$27,$20,$FF,$E6
	.byte $B0,$22,$A9,$00,$8D,$EA,$02,$8D,$EB,$02,$20,$95,$E6,$B0,$E6,$20
	.byte $EA,$E6,$A9,$0B,$85,$17,$20,$95,$E6,$A5,$2C,$85,$26,$A5,$2D,$85
	.byte $27,$4C,$72,$E6,$20,$F9,$EE,$52,$04,$8B,$01,$84,$23,$52,$04,$24
	.byte $03,$52,$04,$24,$FF,$85,$20,$A9,$E4,$85,$27,$A9,$DB,$85,$26,$4C
	.byte $72,$52,$05,$58,$D0,$05,$52,$04,$4E,$A5,$20,$95,$52,$04,$44,$A6
	.byte $2E,$BD,$40,$03,$85,$20,$52,$04,$1B,$22,$25,$2A,$D0,$05,$A0,$83
	.byte $52,$04,$A8,$95,$E6,$B0,$F8,$A5,$28,$05,$29,$D0,$08,$20,$EA,$E6
	.byte $85,$2F,$52,$04,$5A,$52,$04,$08,$30,$41,$A0,$00,$91,$24,$20,$D1
	.byte $E6,$A5,$22,$29,$02,$D0,$0C,$A5,$2F,$C9,$9B,$D0,$06,$20,$BB,$E6
	.byte $4C,$18,$E6,$20,$BB,$E6,$D0,$DB,$52,$05,$17,$1D,$52,$06,$2B,$0A
	.byte $52,$05,$1E,$F3,$A9,$89,$85,$23,$20,$C8,$E6,$A0,$00,$A9,$9B,$52
	.byte $05,$3A,$20,$D8,$E6,$52,$0A,$6C,$87,$52,$0D,$6C,$06,$A5,$2F,$E6
	.byte $28,$D0,$06,$A0,$00,$B1,$24,$85,$2F,$20,$EA,$E6,$08,$52,$04,$2F
	.byte $BB,$E6,$28,$30,$1D,$52,$05,$58,$06,$52,$04,$51,$F0,$11,$52,$05
	.byte $2B,$52,$06,$6A,$05,$A9,$9B,$20,$EA,$52,$07,$52,$84,$23,$A4,$2E
	.byte $B9,$44,$03,$85,$24,$B9,$45,$03,$85,$25,$A2,$00,$8E,$E9,$02,$B5
	.byte $20,$99,$40,$03,$E8,$C8,$E0,$0C,$90,$F5,$A5,$2F,$A6,$2E,$A4,$23
	.byte $60,$A4,$20,$C0,$22,$90,$04,$A0,$85,$B0,$1B,$B9,$1B,$03,$85,$2C
	.byte $B9,$1C,$03,$85,$2D,$A4,$52,$44,$80,$A8,$B1,$2C,$AA,$C8,$B1,$2C
	.byte $85,$2D,$86,$2C,$18,$60,$A5,$28,$D0,$02,$C6,$29,$C6,$28,$52,$04
	.byte $6A,$60,$A5,$24,$D0,$02,$C6,$25,$C6,$24,$60,$E6,$24,$D0,$02,$E6
	.byte $25,$60,$A6,$2E,$38,$BD,$48,$03,$E5,$28,$85,$28,$BD,$49,$03,$E5
	.byte $29,$85,$29,$60,$A0,$92,$20,$F4,$E6,$84,$23,$C0,$00,$60,$AA,$A5
	.byte $2D,$48,$A5,$2C,$48,$8A,$A6,$2E,$60,$38,$A0,$01,$B1,$24,$E9,$31
	.byte $30,$04,$C9,$09,$90,$02,$A9,$00,$85,$21,$E6,$21,$52,$04,$D8,$F0
	.byte $0C,$A0,$21,$D9,$1A,$03,$F0,$09,$88,$88,$88,$10,$F6,$A0,$82,$38
	.byte $60,$98,$85,$20,$18,$60,$00,$35,$04,$04,$35,$04,$06,$02,$08,$0A
	.byte $A5,$08,$F0,$25,$A9,$E9,$85,$4A,$A9,$03,$85,$4B,$A0,$12,$18,$B1
	.byte $4A,$AA,$C8,$71,$4A,$F0,$26,$B1,$4A,$85,$4B,$86,$4A,$20,$56,$CB
	.byte $D0,$1B,$20,$94,$E8,$B0,$16,$90,$E3,$A9,$00,$8D,$FB,$03,$8D,$FC
	.byte $03,$A9,$4F,$D0,$2D,$A9,$00,$A8,$20,$BE,$E7,$10,$01,$60,$18,$AD
	.byte $E7,$02,$6D,$EA,$02,$8D,$12,$03,$AD,$E8,$02,$6D,$EB,$02,$8D,$13
	.byte $03,$38,$AD,$E5,$02,$ED,$12,$03,$AD,$E6,$02,$ED,$13,$03,$B0,$09
	.byte $A9,$4E,$52,$04,$2B,$4C,$6E,$E7,$AD,$EC,$02,$AE,$E7,$02,$8E,$EC
	.byte $02,$AE,$E8,$02,$8E,$ED,$02,$20,$DE,$E7,$30,$E3,$38,$20,$9E,$E8
	.byte $B0,$DD,$90,$B0,$48,$A2,$09,$BD,$D4,$E7,$9D,$00,$03,$CA,$10,$F7
	.byte $8C,$0B,$03,$68,$8D,$0A,$03,$4C,$59,$E4,$4F,$01,$40,$40,$EA,$02
	.byte $1E,$00,$04,$00,$8D,$13,$03,$A2,$00,$8E,$12,$03,$CA,$8E,$15,$03
	.byte $AD,$EC,$02,$6A,$90,$08,$EE,$EC,$02,$D0,$03,$EE,$ED,$02,$AD,$EC
	.byte $02,$8D,$D1,$02,$AD,$ED

; End of cartridge image.


; ---- segment 9: $0500-$0507 (8 bytes) ----
; STAGE 2 depacker config — decoded:
;   $20/$21 = $5800   input start  (seg 8 was loaded here)
;   $22/$23 = $6800   output end   → output ends in $5800..$67FF
;   $24/$25 = $64C6   input end (= seg 8 size + start)
;   $26     = $60     pass-selector B + C
;   $27     = $68     expected sum
	org $0500

s09_L_0500
	brk
	.byte $58,$00,$68,$C6,$64,$60,$68

; End of cartridge image.


; ---- segment 10: $02E2-$02E3 (2 bytes) ----
; Trigger STAGE-2 decompression.
	org $02E2
	.word $0519 ; INITAD

; ---- segment 11: $BD00-$BD35 (54 bytes) ----
; STAGE-2 bank-swap stub.  Same shape as segment 6, retargeted:
;   source = $5800,x      destination = $D800,x      Y = $10 pages
; Copies the 4 KB of stage-2 output ($5800..$67FF) into the hidden
; RAM at $D800..$E7FF (above the OS character ROM / IRQ vectors,
; underneath the OS ROM).
	org $BD00

s11_L_BD00
	ldx #$00
	sei
	stx $D40E
	stx $D400
	lda $D301
	pha
	lda #$FE
	sta $D301
	ldy #$10              ; 16 pages = 4 KB
s11_L_BD14
	lda $5800,x           ; <-- src high SMC'd $58 → $59 → ...
	sta $D800,x           ; <-- dst high SMC'd $D8 → $D9 → ...
	inx
	bne s11_L_BD24
	inc s11_L_BD16
	inc s11_L_BD19
	dey
s11_L_BD24
	cpx #$00
	bne s11_L_BD14
	tya
	bne s11_L_BD14
	pla
	sta $D301
	lda #$40
	sta $D40E
	cli
	rts

; Labels that point inside an instruction's operand
; bytes (or otherwise weren't reached by pc).  Emitted
; as equates so cross-references resolve cleanly.
s11_L_BD16 = $BD16
s11_L_BD19 = $BD19

; End of cartridge image.


; ---- segment 12: $02E2-$02E3 (2 bytes) ----
; Trigger STAGE-2 bank swap.
	org $02E2
	.word $BD00 ; INITAD

; ---- segment 13: $6800-$7E7F (5760 bytes) ----
; STAGE-3 COMPRESSED PAYLOAD.  5760 bytes, A + B + C passes (all
; three depacker stages — first stage with pass A enabled).  First
; byte is the pass-A table size for the Huffman-like decoder.
; Depacker (seg 15) decompresses to $6800..$7FFF (6 KB), then
; seg 16 copies to $E800..$FFFF (top of memory under OS ROM).
	org $6800

s13_L_6800
	.byte $FF,$BE,$16,$AB,$BA,$D5,$00,$02,$92,$A1,$B7,$CF,$DA,$E1,$03,$93
	.byte $B2,$BB,$C2,$E7,$05,$07,$09,$37,$4E,$79,$97,$B8,$DC,$0B,$4F,$67
	.byte $74,$CC,$DD,$0C,$0E,$10,$39,$46,$6F,$82,$94,$B5,$25,$35,$3E,$5C
	.byte $75,$8B,$11,$13,$15,$17,$19,$3B,$76,$B4,$CE,$EF,$16,$1C,$2C,$2E
	.byte $45,$77,$9E,$1B,$1D,$1F,$1D,$3D,$4D,$66,$83,$BC,$C4,$20,$2F,$6B
	.byte $9F,$FC,$22,$24,$26,$28,$59,$BE,$26,$51,$7F,$B1,$2B,$2D,$14,$31
	.byte $52,$A4,$ED,$2F,$49,$62,$7E,$AC,$31,$33,$35,$37,$13,$FA,$6C,$C8
	.byte $39,$3B,$3D,$3F,$2A,$7D,$E4,$40,$32,$8A,$41,$43,$45,$47,$49,$C6
	.byte $4A,$E9,$4C,$4E,$8C,$E0,$0D,$84,$9D,$50,$52,$54,$A6,$40,$C5,$55
	.byte $57,$48,$91,$E8,$5A,$5C,$5E,$09,$69,$EE,$F7,$CA,$61,$63,$A8,$07
	.byte $8E,$FB,$66,$68,$6A,$0A,$6B,$38,$90,$B0,$6F,$71,$73,$08,$75,$54
	.byte $78,$7A,$7C,$7D,$7E,$7F,$81,$A2,$F9,$85,$87,$89,$8A,$8C,$FF,$8E
	.byte $8F,$91,$93,$95,$97,$C9,$99,$9B,$9D,$9F,$A1,$A3,$A5,$A6,$A7,$A9
	.byte $AA,$AC,$AE,$B0,$B1,$B3,$B5,$60,$B8,$AD,$BA,$BC,$BE,$BF,$C1,$C3
	.byte $C5,$C7,$C8,$D0,$CB,$CD,$A5,$D1,$8D,$D0,$D1,$D2,$D4,$D6,$D8,$DA
	.byte $DC,$DE,$02,$E1,$E3,$E5,$E7,$E9,$EB,$ED,$EF,$F1,$F3,$F5,$F7,$F9
	.byte $FB,$FD,$47,$B9,$C3,$D6,$01,$36,$96,$B3,$CB,$D9,$DB,$E3,$87,$AF
	.byte $B6,$C1,$D7,$04,$06,$08,$0A,$43,$5E,$81,$99,$C7,$E2,$1A,$5B,$73
	.byte $9C,$D8,$DF,$0D,$0F,$24,$42,$5F,$72,$89,$9A,$EB,$2B,$3A,$5A,$5D
	.byte $7A,$A3,$12,$14,$16,$18,$21,$71,$8F,$CD,$DE,$1A,$19,$22,$2D,$41
	.byte $61,$7B,$D3,$1C,$1E,$1B,$23,$4B,$50,$6E,$95,$BF,$E5,$1F,$3C,$7C
	.byte $D4,$21,$23,$25,$27,$33,$9B,$29,$3F,$58,$86,$2A,$2C,$2E,$15,$34
	.byte $78,$EA,$F3,$27,$53,$6D,$A7,$30,$32,$34,$36,$38,$1E,$56,$70,$FD
	.byte $3A,$3C,$3E,$12,$6A,$AA,$F2,$17,$63,$F1,$42,$44,$46,$48,$0E,$F6
	.byte $28,$4B,$4D,$57,$AE,$FE,$44,$88,$4F,$51,$53,$11,$BD,$55,$F8,$56
	.byte $58,$0F,$E6,$59,$5B,$5D,$5F,$29,$98,$F4,$60,$D2,$62,$64,$C0,$4A
	.byte $EC,$65,$67,$69,$0B,$F5,$6C,$64,$6D,$6E,$70,$72,$74,$0C,$76,$77
	.byte $79,$7B,$65,$30,$68,$80,$82,$83,$84,$86,$88,$06,$8B,$80,$8D,$18
	.byte $90,$92,$94,$96,$01,$98,$9A,$9C,$9E,$A0,$A2,$A4,$05,$10,$A8,$A0
	.byte $AB,$AD,$AF,$4C,$B2,$B4,$B6,$B7,$B9,$F0,$BB,$BD,$04,$C0,$C2,$C4
	.byte $C6,$00,$C9,$CA,$CC,$85,$CE,$03,$CF,$20,$A9,$D3,$D5,$D7,$D9,$DB
	.byte $DD,$DF,$E0,$E2,$E4,$E6,$E8,$EA,$EC,$EE,$F0,$F2,$F4,$F6,$F8,$FA
	.byte $FC,$01,$C0,$01,$00,$3F,$80,$04,$00,$7C,$00,$00,$01,$FF,$00,$20
	.byte $00,$7C,$00,$04,$03,$FC,$20,$3E,$00,$40,$3F,$E0,$1F,$C0,$41,$FF
	.byte $13,$C0,$0F,$C0,$78,$3F,$80,$9E,$03,$F1,$8B,$F9,$BF,$57,$AF,$DC
	.byte $DF,$F3,$FF,$F5,$DF,$DF,$B9,$F7,$FD,$BC,$8D,$7F,$FE,$FF,$FF,$FF
	.byte $FE,$C3,$B0,$50,$84,$0F,$EA,$50,$56,$80,$F3,$AA,$78,$0F,$47,$4D
	.byte $28,$21,$E0,$0A,$16,$F3,$2D,$4E,$86,$0C,$B5,$4F,$43,$79,$96,$AA
	.byte $BB,$55,$3E,$C3,$D1,$D0,$CB,$58,$AD,$CE,$B9,$2A,$FC,$C3,$60,$B5
	.byte $54,$31,$D3,$20,$75,$22,$E4,$A1,$BF,$76,$A3,$01,$55,$3A,$18,$DD
	.byte $AA,$82,$2A,$D0,$3A,$C2,$B6,$D8,$0C,$9A,$41,$53,$AE,$A2,$10,$D1
	.byte $86,$18,$6E,$1B,$B5,$A0,$8A,$AF,$80,$C8,$CB,$EB,$99,$AE,$BB,$A8
	.byte $21,$9D,$9F,$E4,$10,$C8,$92,$22,$AF,$86,$85,$F7,$6B,$E0,$1F,$60
	.byte $90,$7E,$56,$DC,$1F,$81,$F9,$84,$18,$CE,$66,$B1,$08,$8A,$DF,$82
	.byte $53,$5F,$3F,$B4,$74,$81,$A1,$78,$0E,$02,$E0,$D0,$F0,$C7,$22,$70
	.byte $9D,$74,$20,$EB,$BA,$A0,$B8,$0F,$06,$76,$7F,$94,$2F,$00,$F0,$66
	.byte $C6,$F1,$1E,$19,$E0,$CB,$29,$E0,$CC,$43,$80,$F9,$7D,$42,$F0,$07
	.byte $42,$E0,$89,$96,$02,$07,$F3,$10,$3D,$0B,$9E,$1E,$BC,$9E,$0C,$FF
	.byte $1E,$0C,$9F,$D7,$95,$17,$C0,$04,$D1,$9A,$2F,$80,$7F,$28,$75,$63
	.byte $4B,$8E,$81,$A9,$ED,$8D,$39,$62,$11,$15,$BD,$4F,$4F,$06,$4F,$B0
	.byte $7F,$03,$25,$97,$E9,$BB,$5C,$4D,$4B,$03,$A0,$8A,$A1,$0D,$DA,$C2
	.byte $BA,$AF,$AB,$1B,$3C,$89,$C3,$98,$19,$40,$C4,$D5,$01,$06,$32,$CD
	.byte $35,$51,$9C,$1E,$3D,$D7,$93,$E8,$21,$9F,$E1,$34,$67,$CE,$BB,$1A
	.byte $3B,$D2,$6D,$A0,$48,$1C,$77,$99,$AB,$BC,$8C,$95,$EA,$22,$3C,$19
	.byte $65,$BA,$B1,$A3,$F7,$6E,$FF,$30,$18,$70,$AD,$C9,$3D,$D3,$40,$69
	.byte $5E,$E9,$A5,$74,$AF,$AD,$2F,$01,$9E,$0D,$0F,$48,$58,$23,$30,$C1
	.byte $FA,$BC,$9E,$57,$95,$03,$A9,$26,$3D,$58,$59,$12,$37,$87,$43,$DA
	.byte $BC,$9D,$15,$40,$F6,$AA,$4E,$E0,$7C,$0D,$0D,$21,$78,$74,$56,$42
	.byte $7D,$40,$EA,$3D,$27,$52,$C4,$54,$39,$40,$A0,$2B,$41,$38,$0A,$05
	.byte $56,$8E,$90,$28,$17,$5A,$4D,$80,$7D,$E7,$2E,$6F,$0B,$0D,$C9,$8D
	.byte $E0,$CA,$DF,$27,$33,$CC,$74,$AE,$96,$2B,$FC,$5D,$44,$38,$3D,$52
	.byte $BF,$68,$12,$27,$70,$72,$25,$43,$C5,$2F,$A9,$5A,$F2,$D5,$6E,$D6
	.byte $D1,$90,$29,$1C,$57,$F8,$BA,$6E,$A8,$AE,$22,$EF,$0E,$88,$70,$44
	.byte $6C,$5D,$3D,$DE,$25,$6B,$FE,$35,$63,$4C,$67,$D3,$10,$D8,$D1,$3F
	.byte $AC,$BE,$A2,$1C,$09,$F6,$A7,$1E,$B9,$83,$88,$24,$89,$A7,$A0,$48
	.byte $55,$04,$1A,$C3,$48,$08,$B3,$0B,$BC,$3C,$AF,$26,$08,$2E,$15,$AB
	.byte $16,$EF,$82,$7D,$E7,$26,$6F,$0B,$09,$D8,$B9,$74,$45,$97,$4C,$7A
	.byte $CB,$FA,$A2,$B1,$BF,$BD,$C7,$50,$E4,$01,$2E,$0A,$62,$79,$21,$52
	.byte $9C,$E0,$97,$03,$CA,$DF,$F3,$30,$7C,$6B,$CC,$EB,$76,$E3,$74,$98
	.byte $D3,$D1,$51,$0E,$0F,$03,$50,$F1,$06,$9C,$7A,$B0,$F2,$79,$83,$1B
	.byte $D1,$7D,$43,$66,$32,$33,$09,$CC,$C7,$2A,$0A,$F2,$8D,$44,$39,$32
	.byte $61,$67,$D5,$84,$50,$97,$B0,$72,$A6,$13,$16,$61,$76,$0A,$D0,$0E
	.byte $EF,$3C,$03,$B5,$BE,$2F,$12,$8C,$78,$5B,$C8,$4E,$6F,$9C,$6C,$09
	.byte $DE,$0B,$C1,$92,$8D,$44,$2F,$45,$91,$3B,$C5,$D8,$E4,$BB,$46,$79
	.byte $A4,$A9,$0B,$B1,$C7,$6A,$9A,$87,$6E,$D7,$83,$F2,$4C,$85,$81,$E4
	.byte $C9,$0A,$F9,$2F,$E0,$4E,$4C,$2F,$27,$2E,$39,$2D,$28,$B2,$B5,$ED
	.byte $51,$E1,$8E,$8F,$6B,$E0,$64,$C9,$9F,$D9,$5E,$AD,$DA,$E8,$A8,$2F
	.byte $6E,$07,$4B,$0D,$18,$54,$BD,$AA,$7D,$E1,$7A,$4D,$36,$1F,$75,$98
	.byte $2C,$15,$A0,$28,$7A,$43,$40,$A2,$18,$26,$EA,$E0,$CD,$04,$B6,$3E
	.byte $37,$51,$86,$68,$38,$FC,$98,$89,$46,$A2,$14,$A3,$22,$66,$EA,$25
	.byte $B3,$41,$7A,$2C,$AF,$56,$34,$78,$A3,$51,$0E,$A1,$9E,$5E,$58,$68
	.byte $79,$63,$D1,$44,$23,$E1,$D2,$9A,$B7,$87,$97,$4A,$7E,$7A,$2C,$FE
	.byte $F0,$90,$7D,$43,$6B,$9B,$C1,$EE,$8A,$E4,$C6,$A7,$75,$CA,$DC,$7A
	.byte $5D,$5C,$9C,$CC,$59,$9E,$5D,$78,$F9,$DA,$CC,$DC,$F7,$45,$64,$31
	.byte $BD,$17,$58,$1F,$4B,$8C,$A5,$4A,$05,$D6,$0D,$65,$CB,$25,$4D,$83
	.byte $8F,$56,$5E,$79,$8E,$80,$D2,$A9,$7B,$5F,$0B,$59,$9E,$5A,$CA,$5F
	.byte $84,$D1,$77,$A2,$A1,$ED,$56,$07,$D2,$EB,$DB,$0D,$6E,$08,$AC,$66
	.byte $DC,$5C,$45,$E3,$D5,$97,$A3,$36,$2F,$59,$9F,$4C,$2E,$B0,$7B,$B6
	.byte $54,$87,$70,$BE,$F0,$E9,$7B,$56,$1E,$35,$C3,$BC,$01,$74,$47,$41
	.byte $D4,$6D,$8F,$5F,$2E,$D1,$A8,$D3,$80,$08,$75,$ED,$C0,$32,$1A,$5E
	.byte $02,$87,$A4,$2F,$14,$29,$17,$25,$DC,$C2,$11,$17,$B2,$B2,$DE,$6C
	.byte $AF,$A9,$40,$AB,$2B,$E3,$C6,$DC,$06,$1F,$03,$4D,$04,$2D,$95,$BC
	.byte $70,$C1,$C1,$F0,$1F,$AB,$21,$32,$12,$22,$2E,$5A,$3F,$5A,$76,$43
	.byte $6E,$D0,$A9,$AB,$A1,$32,$1A,$54,$85,$82,$FD,$8D,$39,$AD,$DA,$DD
	.byte $B2,$B7,$87,$61,$A8,$16,$14,$57,$5D,$BD,$B1,$C2,$D4,$3E,$C9,$5E
	.byte $D9,$68,$D8,$E3,$1C,$44,$8D,$42,$F8,$B9,$7D,$B1,$3D,$51,$32,$FB
	.byte $AC,$8B,$C9,$31,$65,$2F,$EA,$0B,$77,$3A,$C4,$55,$17,$CA,$D8,$A7
	.byte $35,$70,$59,$AC,$78,$45,$EA,$73,$55,$2F,$DB,$B2,$EB,$F5,$53,$9A
	.byte $FE,$2F,$5F,$AD,$37,$6A,$A2,$CD,$7F,$17,$9A,$AA,$38,$B0,$3E,$78
	.byte $7F,$BA,$F8,$E5,$47,$F6,$B8,$E5,$4C,$BC,$B4,$3E,$3D,$DD,$A8,$E0
	.byte $C8,$C8,$C8,$57,$E8,$0E,$A6,$C9,$59,$68,$D0,$E3,$C2,$4F,$96,$05
	.byte $B2,$F2,$20,$D4,$3F,$D0,$03,$5C,$93,$65,$3F,$B4,$D0,$BD,$42,$A0
	.byte $15,$ED,$08,$0B,$D4,$11,$80,$C1,$27,$3C,$13,$7F,$40,$39,$D8,$3E
	.byte $B0,$3E,$DA,$9C,$95,$31,$69,$02,$41,$30,$D9,$9D,$2C,$09,$A4,$4A
	.byte $1E,$90,$96,$F3,$E2,$FD,$3A,$95,$6F,$0B,$72,$98,$0C,$C3,$17,$EA
	.byte $E0,$D5,$56,$C4,$C6,$0C,$B5,$D4,$2B,$0B,$29,$CF,$76,$34,$82,$6A
	.byte $16,$12,$0A,$47,$6E,$CB,$44,$9E,$A5,$53,$80,$A7,$52,$AC,$BE,$EA
	.byte $A2,$41,$96,$B0,$6F,$A9,$63,$4C,$71,$FE,$17,$D4,$BB,$C4,$2A,$15
	.byte $02,$86,$90,$A8,$23,$02,$8A,$C8,$5E,$1D,$0F,$48,$54,$B2,$F0,$26
	.byte $25,$9E,$5E,$7F,$1E,$5E,$3F,$67,$26,$43,$F8,$BC,$2C,$06,$6F,$30
	.byte $B7,$2C,$0F,$2B,$74,$2B,$16,$96,$32,$59,$9D,$7D,$DB,$2B,$47,$A3
	.byte $CC,$16,$F3,$F5,$5C,$65,$16,$50,$B6,$67,$B2,$CD,$12,$00,$78,$BD
	.byte $08,$20,$79,$33,$0C,$4E,$2D,$87,$93,$A5,$ED,$50,$AC,$1D,$54,$54
	.byte $9B,$BC,$35,$A1,$B7,$3B,$5F,$FD,$85,$2B,$92,$AC,$6D,$5E,$92,$34
	.byte $70,$0D,$78,$68,$4A,$15,$F3,$0F,$D3,$D6,$A0,$AD,$13,$09,$DC,$6A
	.byte $27,$F9,$0A,$0A,$E7,$8C,$63,$FA,$3B,$36,$59,$C6,$E7,$EC,$B2,$F6
	.byte $F4,$2E,$F5,$D4,$EA,$5D,$D7,$71,$D9,$BB,$FB,$D0,$B9,$6E,$FC,$44
	.byte $22,$2E,$11,$10,$48,$3A,$46,$90,$3B,$37,$82,$22,$2E,$73,$70,$40
	.byte $AC,$6B,$41,$70,$50,$5B,$50,$EC,$D3,$D3,$7B,$BF,$2A,$3B,$1A,$0C
	.byte $77,$D9,$30,$C3,$26,$4E,$A0,$01,$32,$60,$00,$EC,$6A,$A0,$AC,$09
	.byte $98,$CD,$03,$33,$99,$EB,$AA,$A4,$CE,$67,$33,$81,$81,$D7,$53,$E7
	.byte $EF,$9F,$83,$05,$86,$07,$66,$8D,$9F,$BE,$36,$36,$18,$61,$82,$B6
	.byte $34,$04,$C9,$93,$0C,$3A,$81,$12,$67,$A3,$70,$6F,$D5,$1A,$A4,$79
	.byte $D0,$68,$09,$A0,$15,$A0,$5D,$36,$0E,$74,$D2,$6A,$98,$84,$E8,$E8
	.byte $E9,$BB,$8B,$04,$A5,$B0,$63,$8F,$B7,$6B,$22,$2B,$0D,$2C,$BB,$77
	.byte $AA,$2F,$CC,$3B,$1C,$76,$75,$F9,$82,$B6,$4D,$26,$AE,$D9,$27,$35
	.byte $76,$C9,$C6,$A9,$F6,$35,$0D,$04,$BD,$98,$04,$F8,$AD,$17,$C7,$35
	.byte $D5,$74,$61,$E8,$4C,$C5,$E9,$16,$52,$0F,$11,$B2,$41,$50,$5C,$0D
	.byte $FC,$20,$D9,$26,$95,$B1,$B3,$76,$48,$6B,$A9,$36,$10,$2E,$90,$0B
	.byte $4F,$7D,$CB,$72,$3E,$6F,$A9,$00,$0F,$05,$EA,$BA,$3B,$76,$36,$1B
	.byte $1A,$A0,$E0,$94,$0C,$70,$83,$D4,$35,$55,$4A,$8A,$38,$86,$75,$FC
	.byte $37,$7E,$09,$4C,$4B,$48,$A0,$8A,$B3,$BD,$97,$63,$98,$20,$A0,$61
	.byte $20,$80,$57,$A9,$18,$30,$3B,$56,$1C,$3D,$F5,$BD,$15,$1C,$80,$53
	.byte $60,$19,$DB,$7A,$A5,$16,$80,$7A,$1B,$22,$99,$E2,$D9,$33,$DE,$B3
	.byte $96,$1E,$E4,$CE,$FD,$8C,$1C,$E5,$A7,$BE,$D1,$8D,$C2,$D3,$DC,$EE
	.byte $3C,$3C,$B8,$92,$E7,$E7,$6F,$3C,$86,$E4,$FB,$DB,$A8,$52,$07,$CE
	.byte $D4,$74,$01,$E0,$A1,$1C,$14,$75,$01,$E4,$F3,$0B,$C6,$FB,$B4,$A2
	.byte $41,$EA,$94,$95,$72,$F1,$26,$20,$E6,$FB,$E5,$94,$0C,$0F,$72,$50
	.byte $98,$1E,$37,$49,$57,$2B,$C3,$A4,$80,$06,$7E,$E7,$7B,$44,$C1,$AC
	.byte $AB,$C9,$8A,$32,$34,$0C,$BC,$88,$1B,$1A,$AB,$A0,$59,$92,$58,$02
	.byte $2E,$4A,$0C,$1B,$6C,$AE,$12,$F0,$3D,$8A,$2E,$40,$58,$71,$55,$9A
	.byte $15,$65,$0D,$8D,$BC,$C9,$97,$4E,$0A,$9F,$03,$13,$3C,$25,$97,$C9
	.byte $2A,$2E,$C0,$2D,$43,$E6,$7A,$1C,$6E,$D1,$F1,$D6,$DC,$7A,$9B,$53
	.byte $75,$FE,$97,$B7,$5B,$7B,$7B,$65,$A3,$7D,$CF,$43,$8F,$E6,$26,$78
	.byte $4B,$70,$5F,$BB,$7A,$BA,$7F,$01,$C1,$76,$06,$3E,$E5,$0B,$89,$39
	.byte $5B,$28,$16,$E5,$24,$67,$F9,$A4,$4C,$21,$2A,$A7,$09,$52,$6A,$DE
	.byte $8B,$3F,$65,$24,$C6,$48,$4E,$3E,$E5,$DE,$24,$E4,$B1,$FC,$18,$FF
	.byte $84,$A0,$E6,$4F,$3F,$49,$68,$30,$E2,$4A,$FF,$43,$49,$17,$74,$5E
	.byte $B1,$B8,$5B,$CA,$6B,$77,$9B,$49,$68,$1B,$01,$49,$88,$13,$AC,$75
	.byte $09,$78,$22,$58,$12,$45,$CA,$49,$83,$6D,$94,$AE,$3F,$E1,$2F,$62
	.byte $C6,$F6,$BC,$C4,$B0,$24,$FB,$F9,$93,$32,$1C,$5A,$70,$CA,$BC,$65
	.byte $30,$4C,$96,$9C,$32,$AC,$38,$FA,$FD,$8D,$39,$86,$AC,$69,$CD,$C5
	.byte $CA,$1B,$08,$68,$FF,$84,$91,$79,$27,$0E,$24,$B4,$7C,$48,$12,$3D
	.byte $4C,$D2,$57,$FA,$08,$5B,$1C,$38,$DB,$FD,$01,$CD,$8D,$E0,$07,$1F
	.byte $F0,$9C,$21,$8B,$95,$2D,$D8,$D5,$86,$B8,$8B,$6B,$1A,$D4,$85,$B0
	.byte $57,$1D,$FF,$F6,$D1,$DE,$3E,$D2,$08,$31,$26,$86,$40,$5B,$41,$EC
	.byte $86,$C6,$9E,$9D,$83,$52,$6A,$41,$01,$E3,$BF,$E5,$0C,$80,$3C,$77
	.byte $88,$79,$E6,$82,$F5,$8A,$E4,$23,$28,$2F,$5D,$43,$70,$17,$A8,$E3
	.byte $18,$DC,$2D,$8F,$82,$E3,$12,$9A,$7C,$06,$0C,$54,$3C,$03,$F8,$AD
	.byte $4E,$AB,$33,$CB,$21,$0B,$D3,$89,$14,$8C,$44,$B9,$F8,$ED,$94,$44
	.byte $2A,$46,$11,$0E,$9C,$47,$41,$28,$2F,$BC,$3D,$40,$BC,$2E,$DD,$2A
	.byte $33,$CB,$4A,$08,$00,$48,$36,$28,$2C,$02,$5B,$5E,$57,$18,$94,$D9
	.byte $59,$91,$41,$60,$12,$5A,$F9,$5C,$77,$F2,$36,$EF,$99,$F8,$CA,$D8
	.byte $D2,$E5,$11,$03,$C2,$CD,$80,$B8,$5C,$97,$9C,$64,$5C,$B4,$50,$58
	.byte $03,$83,$B3,$77,$0B,$6B,$B2,$56,$5A,$E6,$9C,$10,$05,$A8,$20,$04
	.byte $47,$41,$2A,$08,$2C,$69,$C6,$68,$54,$3A,$73,$FC,$3D,$41,$99,$9A
	.byte $9A,$80,$80,$88,$C9,$F7,$B9,$99,$E7,$D6,$22,$25,$CF,$E4,$E1,$58
	.byte $71,$F0,$53,$7A,$60,$F7,$64,$04,$71,$80,$9F,$30,$43,$0A,$43,$4E
	.byte $17,$27,$F5,$99,$82,$0A,$0B,$01,$8B,$33,$0F,$92,$3B,$64,$20,$F0
	.byte $E9,$31,$03,$C4,$8B,$33,$04,$06,$E8,$4C,$10,$AE,$42,$34,$47,$CD
	.byte $23,$2E,$91,$C3,$A3,$C6,$3C,$5C,$C8,$43,$09,$79,$1E,$C7,$AF,$4D
	.byte $9A,$C6,$8A,$A2,$4B,$54,$F7,$62,$B4,$D3,$88,$F9,$A6,$2E,$C9,$09
	.byte $BE,$AC,$42,$21,$30,$9C,$5A,$71,$3E,$51,$14,$12,$4E,$02,$19,$B9
	.byte $81,$EE,$52,$F0,$E8,$4D,$66,$51,$D0,$9B,$56,$21,$82,$93,$14,$73
	.byte $F4,$16,$04,$23,$E6,$91,$DF,$C8,$BD,$6B,$41,$60,$44,$2F,$4D,$9A
	.byte $18,$47,$CD,$02,$1F,$43,$B1,$B2,$B6,$EC,$B1,$E1,$D0,$EA,$B6,$35
	.byte $9D,$D2,$D1,$32,$E9,$56,$C0,$88,$95,$3F,$08,$F9,$A2,$8D,$60,$6A
	.byte $6C,$0F,$08,$D2,$AD,$80,$74,$A1,$D5,$53,$EE,$E8,$F9,$67,$0F,$65
	.byte $55,$A8,$5B,$3F,$55,$65,$45,$B3,$26,$2A,$69,$C4,$2F,$4E,$11,$F3
	.byte $4B,$25,$2E,$76,$ED,$9F,$1B,$83,$3D,$17,$67,$A3,$58,$59,$4E,$4A
	.byte $8E,$40,$12,$44,$9C,$06,$5C,$ED,$91,$0C,$39,$00,$DE,$2A,$E0,$F5
	.byte $63,$30,$68,$38,$36,$37,$D3,$C8,$21,$4D,$41,$60,$6C,$C1,$AC,$22
	.byte $51,$1C,$92,$34,$D7,$D9,$21,$4B,$E0,$A5,$17,$E8,$08,$08,$E8,$BF
	.byte $41,$D0,$57,$49,$2E,$9E,$BE,$A2,$D0,$09,$85,$BC,$3A,$2D,$00,$99
	.byte $1A,$4A,$61,$E1,$AB,$25,$37,$78,$AC,$93,$37,$B4,$3D,$1D,$16,$80
	.byte $85,$27,$4C,$96,$7C,$16,$F6,$5C,$C3,$95,$97,$AD,$61,$15,$82,$39
	.byte $25,$CF,$DC,$A8,$2A,$E0,$20,$22,$A5,$86,$8B,$2C,$6C,$DC,$63,$A6
	.byte $E9,$2B,$AF,$81,$30,$17,$4A,$DC,$FC,$80,$B8,$D1,$C4,$13,$10,$EE
	.byte $11,$C9,$11,$87,$40,$B2,$43,$1F,$24,$18,$05,$D4,$A8,$EA,$BE,$48
	.byte $61,$CE,$49,$53,$A1,$96,$CC,$EB,$6D,$FF,$C9,$52,$5B,$DE,$81,$56
	.byte $35,$CF,$DF,$6E,$78,$66,$E4,$7B,$70,$25,$54,$16,$04,$D1,$7E,$82
	.byte $CC,$E2,$A4,$43,$A6,$F4,$74,$6C,$06,$25,$2E,$72,$AD,$BE,$5A,$02
	.byte $24,$1D,$C8,$6F,$B4,$3B,$B9,$8B,$82,$4C,$B4,$1F,$0A,$5B,$06,$99
	.byte $54,$A2,$5E,$12,$E0,$9A,$94,$62,$E8,$6E,$07,$F9,$4B,$84,$61,$24
	.byte $ED,$2F,$09,$69,$43,$FF,$81,$29,$91,$F0,$62,$86,$F9,$4C,$56,$1A
	.byte $18,$3E,$BC,$3C,$FD,$3C,$FB,$FD,$E1,$63,$B9,$2B,$12,$76,$36,$FE
	.byte $11,$DE,$88,$51,$AF,$E0,$7F,$0D,$9B,$F1,$26,$22,$91,$A6,$6E,$F2
	.byte $3D,$78,$79,$B9,$90,$8E,$42,$0C,$62,$ED,$28,$C4,$98,$9F,$84,$B4
	.byte $A3,$17,$AB,$19,$BB,$48,$86,$53,$63,$74,$8F,$0D,$62,$E2,$75,$89
	.byte $D9,$1D,$F1,$B3,$3A,$FB,$22,$9F,$84,$61,$26,$2B,$36,$36,$72,$62
	.byte $F6,$88,$C9,$91,$8A,$14,$A3,$A0,$D6,$2E,$E2,$70,$94,$7C,$3A,$84
	.byte $61,$27,$17,$70,$9C,$85,$18,$BB,$84,$64,$A2,$30,$B4,$B3,$30,$A4
	.byte $DA,$78,$74,$5F,$80,$8C,$04,$FE,$2E,$D0,$23,$BB,$22,$ED,$2A,$EF
	.byte $A5,$FC,$6D,$20,$5B,$B9,$CB,$B8,$47,$45,$31,$71,$68,$24,$2F,$C0
	.byte $41,$36,$52,$E7,$8A,$2C,$6C,$F7,$0B,$48,$8E,$82,$71,$F7,$2E,$F1
	.byte $27,$25,$96,$34,$C6,$15,$6E,$CC,$7C,$DB,$B6,$9D,$0B,$A2,$25,$CF
	.byte $EA,$19,$E3,$B4,$C5,$63,$50,$CA,$CF,$1D,$C4,$FB,$48,$B8,$B4,$84
	.byte $61,$27,$F4,$57,$D1,$46,$0C,$59,$4B,$88,$E8,$26,$23,$05,$11,$EA
	.byte $ED,$DC,$D4,$61,$24,$C0,$86,$66,$B8,$60,$B8,$57,$FA,$33,$D9,$46
	.byte $82,$B3,$E5,$86,$18,$18,$BA,$4A,$3F,$86,$CF,$F8,$BC,$A0,$94,$02
	.byte $E2,$74,$12,$80,$F0,$EC,$AC,$C7,$B8,$93,$14,$29,$47,$C7,$2C,$33
	.byte $92,$9D,$63,$19,$83,$46,$5E,$44,$0C,$45,$50,$A6,$13,$B2,$3B,$C1
	.byte $E5,$91,$D4,$C4,$09,$80,$BA,$26,$08,$60,$9C,$FA,$86,$79,$F5,$E4
	.byte $E9,$BC,$06,$21,$82,$21,$C7,$DF,$C5,$ED,$E0,$33,$F7,$A0,$25,$24
	.byte $E0,$F5,$2A,$4F,$CB,$FE,$57,$89,$54,$AF,$BF,$0D,$7C,$80,$CC,$2C
	.byte $3C,$11,$FF,$09,$7B,$68,$FF,$84,$91,$30,$D8,$9A,$0E,$64,$44,$83
	.byte $93,$8B,$81,$49,$09,$21,$49,$09,$32,$6E,$67,$EF,$C0,$1D,$C9,$30
	.byte $38,$AD,$07,$A5,$4A,$FE,$A4,$24,$91,$79,$A6,$02,$23,$38,$4B,$5A
	.byte $32,$15,$26,$AF,$6D,$5C,$C8,$8B,$C2,$09,$36,$EF,$8A,$7E,$4A,$17
	.byte $3F,$72,$29,$F1,$26,$4A,$DB,$32,$72,$BB,$AD,$19,$0A,$95,$4D,$16
	.byte $48,$92,$E4,$CC,$87,$08,$CE,$3A,$2A,$A6,$A0,$CA,$ED,$A8,$6C,$3C
	.byte $34,$C0,$F5,$AE,$76,$8E,$EE,$CE,$D2,$FC,$03,$B0,$8E,$12,$D6,$1C
	.byte $67,$4D,$A2,$A4,$C2,$9B,$83,$F7,$56,$94,$3F,$4C,$47,$F8,$28,$1B
	.byte $B4,$78,$DC,$04,$53,$72,$E1,$C7,$DC,$4C,$5D,$92,$43,$7C,$0A,$C6
	.byte $D2,$7C,$58,$EF,$E4,$61,$EA,$84,$8C,$64,$C8,$E2,$E1,$F2,$C3,$0D
	.byte $99,$E5,$9A,$31,$B4,$99,$A7,$E2,$D4,$13,$08,$C2,$4D,$8D,$1F,$C4
	.byte $52,$34,$78,$79,$08,$9D,$DC,$58,$71,$D4,$FA,$F7,$BD,$E7,$BD,$4D
	.byte $2B,$F5,$55,$68,$54,$95,$73,$C5,$AE,$0C,$80,$BA,$F4,$DF,$1B,$49
	.byte $BA,$C9,$2D,$53,$26,$7E,$25,$05,$05,$4B,$F0,$12,$81,$0E,$40,$76
	.byte $10,$12,$19,$00,$A2,$FE,$07,$EE,$52,$35,$19,$01,$9B,$96,$67,$6C
	.byte $B8,$7F,$C8,$67,$89,$7F,$FA,$E0,$26,$C8,$4E,$09,$78,$9A,$C2,$92
	.byte $D0,$12,$35,$31,$AC,$38,$A7,$58,$AE,$42,$33,$C8,$29,$43,$FE,$80
	.byte $C8,$FD,$61,$C6,$DD,$AD,$BE,$6E,$27,$02,$DD,$A3,$C1,$58,$08,$A6
	.byte $22,$24,$4F,$DC,$64,$CD,$C0,$47,$DD,$45,$5D,$A2,$A4,$A4,$BF,$87
	.byte $A9,$B5,$3C,$9E,$61,$B4,$B0,$27,$2B,$29,$AB,$B3,$3A,$C3,$E9,$98
	.byte $5D,$BB,$C6,$F7,$9A,$C2,$3E,$69,$08,$87,$4F,$50,$F0,$BB,$A6,$6E
	.byte $0E,$13,$C1,$4E,$C2,$01,$68,$D6,$CA,$A8,$94,$55,$99,$8B,$B1,$91
	.byte $91,$9D,$96,$38,$42,$50,$38,$42,$BA,$0E,$12,$FE,$03,$1F,$2F,$C6
	.byte $6E,$50,$AA,$46,$83,$B9,$8B,$21,$1A,$06,$23,$37,$28,$C4,$C4,$80
	.byte $8A,$6C,$46,$82,$C6,$CA,$D9,$78,$BF,$37,$28,$3E,$AA,$46,$81,$22
	.byte $98,$A6,$4F,$F3,$0A,$08,$00,$60,$71,$1B,$95,$E9,$7A,$37,$7F,$A1
	.byte $A3,$75,$E8,$7A,$3B,$37,$70,$B6,$BB,$2A,$08,$00,$5A,$E6,$9C,$4D
	.byte $05,$A8,$2C,$06,$16,$36,$C8,$90,$65,$88,$39,$E9,$FD,$32,$ED,$F3
	.byte $AE,$66,$4B,$17,$0E,$85,$E5,$A0,$4C,$EB,$52,$0A,$09,$D9,$E4,$C9
	.byte $97,$96,$9F,$B0,$EF,$33,$28,$08,$1C,$BB,$C1,$66,$67,$A8,$00,$F2
	.byte $59,$0B,$98,$A3,$46,$BD,$42,$B8,$9C,$76,$CA,$E2,$29,$AC,$CC,$B8
	.byte $B2,$C1,$36,$59,$73,$A0,$BD,$BB,$47,$03,$0B,$A6,$CC,$B6,$FD,$81
	.byte $FC,$84,$C4,$38,$F0,$CF,$3E,$B2,$F2,$2C,$C4,$6F,$0A,$14,$98,$81
	.byte $38,$15,$02,$00,$F0,$B3,$F4,$50,$20,$05,$02,$00,$24,$4F,$CD,$14
	.byte $0B,$72,$92,$54,$E8,$D1,$B3,$55,$B8,$07,$17,$80,$DB,$FC,$5C,$2D
	.byte $CB,$D0,$5A,$2B,$0D,$31,$F5,$62,$49,$D6,$C6,$DA,$6A,$FF,$40,$73
	.byte $0F,$09,$24,$B0,$83,$E0,$AB,$2B,$59,$FC,$7C,$B3,$91,$CC,$8F,$3F
	.byte $63,$EC,$84,$79,$69,$02,$28,$7E,$9F,$2C,$81,$C8,$F3,$12,$4B,$03
	.byte $CA,$11,$04,$3C,$3C,$FB,$FD,$E6,$9A,$F3,$8F,$A4,$A7,$54,$C2,$CF
	.byte $96,$27,$9F,$BF,$27,$43,$B9,$3E,$15,$9B,$1A,$54,$84,$6D,$3A,$A0
	.byte $C7,$8F,$0F,$52,$09,$E0,$F1,$97,$91,$67,$87,$9B,$BC,$5C,$CA,$1B
	.byte $08,$68,$9C,$65,$1D,$2F,$E2,$EE,$C6,$A0,$5D,$CA,$21,$A1,$15,$F4
	.byte $93,$F8,$BB,$92,$97,$9B,$B6,$23,$0B,$4C,$5D,$A0,$60,$21,$9B,$98
	.byte $1E,$E5,$2D,$E4,$F2,$E8,$6D,$7B,$8D,$EF,$20,$6D,$5D,$8B,$9E,$0B
	.byte $C2,$5A,$50,$FF,$DD,$9D,$BA,$21,$2F,$A4,$C4,$2A,$44,$ED,$D1,$8B
	.byte $B4,$A3,$17,$84,$79,$4B,$91,$0C,$A6,$22,$5C,$FF,$AF,$65,$2D,$DE
	.byte $EA,$67,$B1,$0C,$A6,$DD,$9C,$E0,$94,$B9,$87,$47,$B6,$1D,$E6,$EE
	.byte $17,$16,$91,$18,$49,$C2,$1B,$21,$0C,$18,$B2,$3D,$62,$DD,$AF,$40
	.byte $94,$B9,$63,$4C,$D6,$36,$F0,$AA,$23,$A0,$9C,$0F,$FF,$48,$4C,$43
	.byte $88,$2F,$BE,$15,$66,$5E,$5A,$42,$41,$09,$6D,$C3,$55,$6A,$16,$12
	.byte $45,$80,$9F,$64,$44,$44,$5C,$91,$D8,$6C,$05,$C2,$E3,$20,$A2,$01
	.byte $17,$29,$2C,$36,$02,$A8,$A2,$04,$BE,$E5,$8D,$0B,$B3,$39,$00,$FA
	.byte $77,$AD,$82,$D7,$0B,$88,$0A,$BF,$01,$2F,$B8,$ED,$93,$E0,$08,$B9
	.byte $9F,$C6,$F4,$80,$8B,$3B,$D8,$44,$3A,$6D,$87,$88,$03,$0E,$BF,$28
	.byte $16,$E5,$12,$42,$DC,$A9,$8B,$11,$11,$73,$3E,$ED,$87,$86,$B1,$BD
	.byte $F1,$AB,$0E,$3E,$05,$99,$E5,$AC,$61,$0B,$9F,$B8,$5B,$66,$4B,$0D
	.byte $83,$C7,$14,$92,$CA,$7A,$09,$6E,$A7,$5D,$59,$98,$3A,$18,$15,$C0
	.byte $62,$E5,$02,$41,$84,$BA,$48,$83,$01,$1A,$14,$01,$E4,$E8,$92,$0A
	.byte $34,$07,$E5,$02,$41,$21,$38,$F2,$26,$74,$95,$7A,$2A,$24,$83,$02
	.byte $61,$01,$11,$F2,$C2,$79,$13,$3F,$29,$22,$09,$0C,$F7,$9D,$F2,$85
	.byte $00,$90,$9C,$59,$30,$F4,$BD,$7A,$2A,$34,$06,$37,$C4,$04,$59,$DF
	.byte $60,$C2,$40,$45,$93,$09,$DE,$FB,$C0,$3B,$30,$B6,$06,$A1,$B3,$4F
	.byte $25,$72,$FF,$F5,$C0,$E3,$B1,$BF,$D2,$38,$DF,$1D,$0E,$60,$C3,$94
	.byte $26,$4E,$0F,$05,$E3,$7C,$94,$26,$74,$EF,$02,$63,$60,$0E,$15,$E4
	.byte $79,$99,$E1,$03,$07,$00,$CB,$BD,$B9,$7F,$FE,$07,$9D,$A1,$3D,$58
	.byte $49,$8B,$1F,$C7,$FC,$91,$33,$3F,$FF,$00,$76,$26,$E0,$4D,$4A,$38
	.byte $3E,$19,$7C,$AF,$1F,$E9,$53,$C7,$C6,$A3,$F8,$B8,$3D,$49,$06,$6E
	.byte $36,$0E,$2D,$F2,$27,$F0,$BA,$C9,$DF,$65,$75,$C4,$F3,$24,$C3,$99
	.byte $E5,$28,$E0,$F9,$03,$E5,$78,$5D,$52,$A7,$8F,$91,$E2,$34,$07,$3C
	.byte $CA,$25,$E1,$2C,$92,$2F,$4A,$E0,$22,$98,$54,$A0,$47,$95,$67,$69
	.byte $7E,$01,$D8,$45,$B0,$22,$DF,$23,$12,$29,$18,$91,$4F,$A8,$2B,$80
	.byte $4D,$D5,$18,$5A,$28,$2C,$0A,$4B,$81,$8B,$88,$11,$DD,$91,$77,$9B
	.byte $96,$36,$70,$25,$CF,$FA,$FA,$9D,$60,$A0,$B0,$22,$45,$3F,$09,$21
	.byte $02,$92,$EB,$77,$7D,$C5,$A7,$EC,$0F,$20,$09,$E4,$79,$84,$24,$00
	.byte $79,$42,$41,$AC,$33,$41,$04,$22,$1D,$30,$C9,$D4,$6A,$04,$89,$72
	.byte $5E,$03,$9C,$B7,$11,$F8,$C7,$64,$79,$C1,$1C,$8E,$21,$0C,$A5,$D6
	.byte $B2,$53,$B5,$12,$91,$E4,$CC,$A5,$08,$67,$94,$AD,$77,$F2,$33,$BC
	.byte $42,$59,$2F,$84,$EF,$17,$12,$97,$34,$BC,$A7,$AC,$22,$12,$D6,$46
	.byte $42,$94,$4E,$62,$9E,$32,$A1,$4C,$E1,$77,$09,$10,$CE,$4A,$5D,$61
	.byte $45,$2A,$81,$C5,$88,$AA,$06,$C0,$43,$6C,$4E,$BA,$33,$9D,$07,$3E
	.byte $E2,$EC,$8F,$FC,$E0,$5A,$96,$70,$E6,$C2,$62,$3B,$B7,$0A,$0F,$8C
	.byte $26,$79,$8D,$1A,$DC,$8C,$67,$27,$35,$E1,$93,$89,$1E,$14,$C5,$18
	.byte $F5,$D4,$29,$57,$54,$72,$45,$32,$12,$78,$DF,$09,$AB,$D2,$38,$22
	.byte $A8,$79,$F9,$D2,$72,$4C,$9D,$FD,$46,$BA,$4F,$53,$CE,$FE,$11,$93
	.byte $96,$E8,$CE,$9A,$9C,$42,$9F,$48,$47,$33,$4B,$5A,$90,$17,$77,$38
	.byte $45,$18,$A9,$70,$A2,$F2,$85,$38,$D7,$B4,$73,$74,$84,$E5,$22,$E2
	.byte $89,$F3,$DC,$4E,$11,$50,$8E,$68,$87,$14,$A6,$24,$7C,$05,$B3,$9A
	.byte $E3,$8A,$1A,$05,$19,$69,$06,$77,$54,$DA,$64,$5E,$10,$19,$D1,$CC
	.byte $3A,$A2,$3F,$E0,$DF,$0A,$DE,$A3,$46,$16,$21,$75,$9E,$A3,$E4,$CA
	.byte $B5,$2E,$E3,$4E,$3A,$88,$EA,$B9,$A3,$01,$FD,$25,$1A,$3C,$A3,$9C
	.byte $A3,$EB,$46,$1C,$58,$95,$46,$D4,$8C,$52,$EE,$A3,$EF,$8F,$BC,$33
	.byte $5E,$AC,$8E,$CD,$46,$D6,$8F,$69,$12,$BD,$06,$A3,$66,$1A,$11,$13
	.byte $E3,$4E,$04,$2E,$B1,$81,$2F,$E1,$E5,$D2,$01,$5A,$00,$E8,$9E,$95
	.byte $42,$E2,$11,$27,$4C,$1E,$ED,$BE,$7C,$1E,$20,$37,$8F,$40,$4A,$61
	.byte $E1,$15,$D1,$01,$15,$07,$A0,$F7,$65,$65,$C6,$FA,$A5,$65,$A2,$C3
	.byte $9D,$12,$17,$5E,$9B,$28,$5C,$43,$B2,$49,$CD,$E0,$A5,$11,$00,$80
	.byte $8A,$88,$81,$D1,$64,$B5,$0E,$49,$67,$DC,$21,$81,$40,$04,$D5,$8C
	.byte $39,$00,$31,$A6,$07,$D6,$93,$E0,$78,$79,$9A,$28,$2B,$20,$A1,$CE
	.byte $05,$1D,$40,$F2,$B5,$27,$40,$51,$D4,$07,$02,$7A,$57,$63,$8E,$F6
	.byte $5D,$AA,$37,$33,$26,$27,$B7,$2E,$5E,$15,$A5,$0A,$40,$DE,$E8,$05
	.byte $1D,$00,$18,$29,$03,$74,$EC,$9A,$B2,$B2,$ED,$03,$9E,$96,$95,$96
	.byte $94,$0E,$42,$3D,$72,$28,$EA,$02,$62,$4D,$27,$40,$3C,$3A,$3A,$80
	.byte $99,$19,$50,$14,$94,$04,$D3,$48,$0F,$86,$2A,$03,$A0,$53,$96,$97
	.byte $BE,$76,$A8,$18,$70,$CC,$1A,$3E,$76,$A1,$50,$1F,$DD,$04,$60,$31
	.byte $83,$9F,$27,$26,$37,$0B,$6F,$92,$35,$3E,$C9,$68,$4C,$E4,$61,$E1
	.byte $D1,$73,$06,$50,$EF,$27,$17,$27,$5C,$12,$D7,$98,$E8,$0D,$2A,$C0
	.byte $FA,$5D,$20,$1A,$D5,$4F,$1A,$F6,$5F,$5A,$6E,$02,$27,$16,$C2,$9B
	.byte $80,$F0,$B3,$D1,$E6,$6D,$4B,$A0,$43,$BE,$EB,$D5,$1C,$A2,$CD,$BB
	.byte $15,$4C,$3D,$1D,$17,$30,$3C,$16,$34,$4E,$2A,$7C,$ED,$43,$48,$5F
	.byte $DD,$15,$90,$BD,$8A,$07,$58,$BB,$D8,$B6,$89,$A0,$96,$D6,$AB,$4B
	.byte $1B,$34,$89,$C5,$B0,$F4,$54,$DC,$06,$16,$53,$97,$58,$D1,$F9,$43
	.byte $C3,$CC,$DB,$52,$6C,$61,$0F,$05,$6E,$B1,$36,$17,$BA,$02,$7A,$15
	.byte $43,$34,$EE,$C6,$88,$9E,$62,$8A,$1D,$AC,$AE,$0D,$BB,$E2,$B6,$46
	.byte $A2,$2A,$92,$6B,$4D,$A8,$90,$83,$D5,$6F,$42,$1A,$31,$74,$08,$4C
	.byte $FE,$B9,$44,$3E,$AC,$AC,$2C,$4D,$99,$2C,$AC,$C8,$DC,$84,$4C,$9B
	.byte $0F,$72,$45,$CE,$D7,$63,$6F,$18,$D4,$9B,$0A,$2E,$60,$83,$A3,$52
	.byte $6F,$74,$D0,$1A,$56,$16,$26,$C9,$85,$0C,$21,$0D,$78,$82,$2E,$76
	.byte $B8,$22,$ED,$90,$8F,$0D,$90,$33,$48,$B9,$10,$3D,$AE,$2E,$76,$B8
	.byte $7A,$A7,$AF,$2A,$98,$33,$1F,$58,$1F,$6D,$4B,$DA,$F6,$5E,$8A,$8E
	.byte $BF,$3C,$3D,$53,$65,$F7,$5D,$1D,$7E,$B7,$7A,$36,$0C,$DE,$3A,$94
	.byte $54,$4E,$56,$EA,$C6,$AF,$62,$91,$AF,$67,$60,$CD,$E7,$22,$62,$4C
	.byte $48,$C5,$AC,$AD,$85,$12,$2D,$84,$05,$17,$BD,$84,$06,$28,$0A,$BC
	.byte $3A,$17,$55,$F3,$0A,$68,$AB,$EB,$4E,$EA,$FE,$BA,$1B,$5B,$70,$2F
	.byte $BC,$3A,$13,$AB,$E6,$F4,$57,$55,$01,$5D,$55,$09,$18,$93,$06,$A8
	.byte $DC,$2B,$5C,$1C,$94,$0B,$AC,$56,$DB,$0C,$51,$15,$5E,$97,$4E,$BA
	.byte $D1,$AE,$AF,$71,$8A,$1D,$AD,$83,$6A,$8C,$6C,$04,$D5,$1B,$84,$3C
	.byte $70,$AD,$0F,$10,$D0,$CD,$56,$0B,$E0,$1B,$AB,$CD,$A4,$82,$06,$F7
	.byte $33,$58,$EB,$56,$B7,$8F,$E8,$0A,$D0,$2A,$B1,$33,$22,$8A,$DB,$62
	.byte $0D,$62,$CE,$89,$88,$91,$AD,$6F,$0E,$82,$38,$18,$40,$55,$E0,$D7
	.byte $22,$7C,$66,$A8,$9B,$C4,$70,$3B,$64,$1B,$A9,$D0,$BC,$82,$04,$CC
	.byte $A3,$02,$38,$09,$2D,$53,$AD,$99,$C5,$3C,$6C,$34,$65,$B3,$3C,$C2
	.byte $82,$38,$1B,$C5,$79,$AC,$74,$D9,$AE,$26,$64,$50,$AD,$B6,$23,$35
	.byte $44,$F5,$AB,$78,$8E,$0F,$0A,$0D,$49,$B0,$30,$6D,$5C,$3B,$AB,$D5
	.byte $28,$1D,$70,$27,$D8,$D9,$62,$36,$F0,$55,$B8,$7F,$E0,$3D,$52,$95
	.byte $AA,$92,$08,$2C,$68,$BD,$8D,$91,$50,$CD,$5A,$2B,$AB,$0A,$0B,$82
	.byte $C6,$8E,$B5,$71,$C1,$CE,$48,$54,$78,$D6,$D0,$3E,$95,$24,$CF,$E3
	.byte $5B,$19,$BC,$AC,$90,$FF,$D7,$DB,$4E,$06,$24,$10,$38,$5B,$B1,$44
	.byte $C3,$C5,$47,$85,$03,$60,$D0,$66,$72,$0D,$C2,$2F,$44,$DD,$7F,$CD
	.byte $14,$0C,$6D,$BC,$98,$DA,$51,$9D,$E5,$7B,$0E,$1E,$01,$F6,$3F,$31
	.byte $65,$6E,$B6,$D7,$E2,$F4,$51,$7A,$25,$12,$51,$37,$B4,$45,$0A,$0D
	.byte $16,$A1,$AA,$AF,$94,$42,$8F,$78,$19,$D7,$F0,$D9,$BE,$29,$D4,$33
	.byte $E8,$2D,$E4,$93,$3B,$26,$77,$C0,$1D,$B8,$1D,$EF,$3C,$03,$B7,$36
	.byte $37,$89,$5A,$FA,$03,$0E,$64,$A1,$5E,$F7,$55,$60,$03,$61,$F8,$39
	.byte $98,$68,$50,$E7,$50,$DB,$83,$6E,$49,$44,$20,$44,$3B,$EC,$3E,$7B
	.byte $98,$01,$79,$5E,$43,$0C,$98,$1C,$02,$07,$C6,$F6,$57,$D7,$10,$6C

; End of cartridge image.


; ---- segment 14: $0500-$0507 (8 bytes) ----
; STAGE 3 depacker config — decoded:
;   $20/$21 = $6800   input start  (= where seg 13 was loaded)
;   $22/$23 = $8000   output end   → output ends in $6800..$7FFF
;   $24/$25 = $7E80   input end
;   $26     = $E0     pass-selector A + B + C  (all three passes)
;   $27     = $FA     expected sum
	org $0500

s14_L_0500
	brk
	.byte $68,$00,$80,$80,$7E,$E0,$FA

; End of cartridge image.


; ---- segment 15: $02E2-$02E3 (2 bytes) ----
; Trigger STAGE-3 decompression.
	org $02E2
	.word $0519 ; INITAD

; ---- segment 16: $BD00-$BD35 (54 bytes) ----
; STAGE-3 bank-swap stub.  Same shape as segments 6/11, retargeted
; AND with a larger size:
;   source = $6800,x      destination = $E800,x      Y = $18 pages
; Copies 6 KB (24 × 256 bytes) from $6800..$7FFF into the hidden
; RAM at $E800..$FFFF — that is the top of memory, behind the OS
; ROM's IRQ/NMI vectors and floating-point routines.
	org $BD00

s16_L_BD00
	ldx #$00
	sei
	stx $D40E
	stx $D400
	lda $D301
	pha
	lda #$FE
	sta $D301
	ldy #$18              ; 24 pages = 6 KB
s16_L_BD14
	lda $6800,x           ; src high SMC'd $68 → $69 → ...
	sta $E800,x           ; dst high SMC'd $E8 → $E9 → ...
	inx
	bne s16_L_BD24
	inc s16_L_BD16
	inc s16_L_BD19
	dey
s16_L_BD24
	cpx #$00
	bne s16_L_BD14
	tya
	bne s16_L_BD14
	pla
	sta $D301
	lda #$40
	sta $D40E
	cli
	rts

; Labels that point inside an instruction's operand
; bytes (or otherwise weren't reached by pc).  Emitted
; as equates so cross-references resolve cleanly.
s16_L_BD16 = $BD16
s16_L_BD19 = $BD19

; End of cartridge image.


; ---- segment 17: $02E2-$02E3 (2 bytes) ----
; Trigger STAGE-3 bank swap.  This is the LAST bank-swap in the
; chain — stages 4..8 land in normal RAM, no swap needed.
	org $02E2
	.word $BD00 ; INITAD

; ---- segment 18: $2080-$3038 (4025 bytes) ----
; STAGE-4 COMPRESSED PAYLOAD.  4025 bytes, A + B + C passes.  This
; is the FIRST stage whose output stays in normal RAM (no bank-
; swap follows seg 20).  Depacker decompresses into $2080..$3FFF
; (~8 KB) — that area includes the custom charset at $3C00 (set
; by segment 33's `CHBAS := $3C`).
	org $2080

s18_L_2080
	.byte $F2,$38,$10,$5B,$83,$94,$9B,$A7,$AE,$B6,$BC,$D6,$DA,$E0,$E5,$EC
	.byte $F2,$00,$02,$04,$06,$08,$0A,$0C,$39,$74,$8A,$97,$A6,$BF,$C6,$E1
	.byte $0E,$3A,$3E,$58,$77,$89,$8F,$B7,$E3,$E9,$F3,$F9,$10,$12,$14,$16
	.byte $18,$1A,$1C,$33,$6C,$73,$81,$9E,$D1,$FA,$1D,$1E,$3D,$5C,$86,$AF
	.byte $CE,$1F,$21,$23,$25,$27,$16,$4A,$5E,$7C,$C3,$DF,$32,$53,$70,$90
	.byte $FB,$2A,$2C,$2E,$30,$32,$34,$36,$26,$A4,$F7,$37,$1F,$24,$49,$51
	.byte $C5,$CF,$38,$3A,$3C,$29,$56,$B1,$13,$27,$31,$61,$7B,$B9,$3E,$40
	.byte $42,$44,$46,$48,$6B,$95,$22,$41,$6D,$4A,$4C,$5A,$A2,$0D,$19,$45
	.byte $63,$67,$4E,$50,$52,$54,$56,$0B,$12,$1A,$BD,$2A,$57,$59,$5B,$5D
	.byte $1B,$60,$D4,$14,$5D,$60,$62,$64,$F0,$2D,$7D,$67,$69,$28,$A5,$6B
	.byte $6D,$6F,$71,$0E,$C0,$74,$0A,$77,$79,$40,$CC,$7B,$7D,$30,$7F,$81
	.byte $83,$85,$87,$20,$88,$8A,$8C,$8E,$85,$A8,$91,$92,$FC,$94,$18,$97
	.byte $99,$9B,$9D,$9F,$54,$02,$A2,$44,$A5,$A7,$A8,$A9,$AB,$AD,$AF,$07
	.byte $B2,$B4,$B6,$B7,$B9,$8D,$BB,$BC,$BE,$C0,$C2,$C4,$C6,$05,$C9,$CB
	.byte $CC,$CE,$D0,$42,$D3,$D5,$D6,$D8,$DA,$DB,$DD,$DF,$E1,$E3,$E4,$E6
	.byte $E8,$EA,$EC,$EE,$F0,$43,$76,$92,$9A,$A3,$AC,$B4,$B8,$C2,$D8,$DB
	.byte $E2,$E7,$EF,$F6,$01,$03,$05,$07,$09,$0B,$0D,$71,$87,$91,$A1,$BA
	.byte $C1,$DD,$F1,$36,$3B,$52,$59,$78,$8E,$9F,$C4,$E4,$ED,$F4,$0F,$11
	.byte $13,$15,$17,$19,$1B,$1C,$37,$72,$79,$99,$BE,$EA,$FD,$1D,$38,$4F
	.byte $64,$96,$C7,$1E,$20,$22,$24,$26,$28,$35,$4E,$68,$84,$D3,$E8,$4B
	.byte $6E,$8C,$CD,$29,$2B,$2D,$2F,$31,$33,$35,$25,$4C,$CA,$F8,$17,$21
	.byte $48,$4D,$AB,$C8,$FE,$39,$3B,$3D,$47,$98,$E6,$23,$2B,$34,$6F,$7E
	.byte $EE,$3F,$41,$43,$45,$47,$62,$75,$49,$3C,$66,$7F,$4B,$4D,$80,$D7
	.byte $11,$3F,$46,$65,$F5,$4F,$51,$53,$55,$57,$0F,$15,$69,$58,$2C,$D2
	.byte $5A,$5C,$5E,$2E,$9D,$5F,$50,$C9,$61,$63,$D5,$65,$5F,$66,$68,$6A
	.byte $6A,$CB,$6C,$6E,$70,$72,$2F,$73,$75,$76,$78,$09,$88,$7A,$7C,$7E
	.byte $A0,$80,$82,$84,$86,$01,$AD,$89,$8B,$8D,$8F,$0C,$90,$FF,$03,$93
	.byte $95,$96,$98,$9A,$9C,$9E,$A0,$A1,$AA,$A3,$A4,$A6,$D0,$55,$AA,$AC
	.byte $AE,$B0,$B1,$B3,$B5,$08,$B8,$06,$BA,$A9,$BD,$BF,$C1,$C3,$C5,$C7
	.byte $C8,$CA,$10,$CD,$CF,$D1,$D2,$D4,$04,$D7,$D9,$00,$DC,$DE,$E0,$E2
	.byte $7A,$E5,$E7,$E9,$EB,$ED,$EF,$00,$00,$00,$07,$FF,$E0,$00,$10,$00
	.byte $00,$3F,$FF,$00,$01,$00,$0F,$FE,$00,$00,$0F,$FF,$C0,$40,$01,$F8
	.byte $00,$01,$FF,$C2,$07,$80,$01,$FF,$80,$87,$E0,$87,$C8,$F8,$7F,$8E
	.byte $F0,$F9,$FF,$1F,$E3,$4E,$FF,$E9,$BD,$7F,$BF,$73,$7F,$FB,$DF,$BD
	.byte $F7,$FD,$FF,$FE,$69,$35,$0E,$CE,$9A,$68,$10,$C9,$D3,$A7,$69,$4F
	.byte $54,$94,$21,$09,$65,$B3,$EE,$85,$9A,$9A,$7A,$1E,$66,$2F,$43,$50
	.byte $E9,$83,$DD,$41,$86,$9E,$89,$74,$A5,$28,$C3,$12,$59,$65,$A2,$8C
	.byte $F2,$D2,$B0,$C3,$16,$ED,$F2,$D2,$E9,$E8,$43,$96,$AE,$D3,$D0,$81
	.byte $98,$F4,$55,$F2,$CB,$E1,$BE,$72,$C9,$7D,$D9,$DB,$B0,$A3,$EA,$41
	.byte $97,$20,$22,$65,$7C,$92,$64,$92,$AB,$84,$49,$55,$92,$64,$92,$49
	.byte $55,$9D,$92,$57,$0D,$BF,$54,$D5,$44,$AA,$00,$30,$95,$00,$15,$44
	.byte $AA,$15,$00,$13,$B3,$0F,$C3,$6F,$D5,$34,$1E,$41,$E1,$E1,$03,$C3
	.byte $83,$C8,$38,$3C,$39,$D9,$7F,$1C,$36,$FD,$53,$4C,$CA,$44,$A7,$D0
	.byte $E8,$90,$BE,$64,$5F,$C2,$8F,$6B,$75,$CC,$F0,$9D,$D7,$AF,$B0,$43
	.byte $B5,$B9,$69,$9E,$13,$B9,$6C,$B4,$CA,$E4,$CA,$E2,$E7,$6B,$4C,$CA
	.byte $6D,$4F,$A1,$DB,$59,$33,$39,$3C,$28,$F6,$B7,$96,$8E,$4E,$4F,$20
	.byte $8F,$46,$17,$20,$8F,$2E,$21,$55,$C3,$BA,$D4,$CA,$87,$0B,$B7,$45
	.byte $BA,$FD,$05,$E2,$5C,$2A,$D5,$57,$08,$17,$93,$D8,$65,$D1,$6E,$BF
	.byte $48,$81,$2E,$17,$9C,$7D,$8B,$58,$FC,$2E,$DD,$16,$E5,$BD,$2D,$2E
	.byte $19,$5F,$E2,$C0,$3D,$5E,$01,$93,$51,$9E,$86,$A3,$3E,$4F,$64,$68
	.byte $BE,$21,$B8,$88,$15,$8E,$D1,$E4,$A8,$66,$AF,$88,$69,$0C,$6C,$76
	.byte $95,$8E,$D5,$F0,$CD,$71,$E1,$74,$DD,$8E,$D5,$18,$66,$A8,$0E,$B5
	.byte $C2,$41,$33,$D8,$3B,$2C,$68,$66,$A6,$04,$F0,$64,$90,$F6,$15,$8E
	.byte $DB,$CF,$45,$97,$20,$59,$05,$F8,$ED,$C6,$00,$F4,$A8,$2A,$03,$E8
	.byte $52,$2B,$2B,$EF,$4D,$AF,$28,$76,$65,$5E,$B8,$41,$64,$3B,$4A,$88
	.byte $69,$40,$16,$94,$2A,$68,$EE,$A5,$38,$B4,$75,$81,$40,$06,$8F,$16
	.byte $50,$A7,$84,$14,$1E,$C2,$AE,$83,$84,$A8,$86,$8E,$CC,$F3,$04,$30
	.byte $ED,$2A,$1D,$AB,$C5,$4D,$22,$3A,$F1,$07,$79,$B2,$75,$57,$32,$03
	.byte $55,$C3,$D5,$F6,$1E,$D7,$2F,$6D,$ED,$BC,$C3,$70,$BF,$92,$27,$32
	.byte $80,$96,$DE,$5C,$5B,$79,$27,$DA,$BF,$1D,$A7,$B9,$6B,$C5,$07,$D4
	.byte $51,$3E,$D6,$4E,$AA,$E2,$00,$DC,$76,$D6,$74,$1B,$0C,$DE,$96,$2D
	.byte $4B,$DB,$8B,$22,$44,$A1,$1E,$17,$E8,$00,$F4,$5B,$5F,$8E,$D7,$1D
	.byte $3B,$B6,$AE,$94,$56,$FA,$FC,$42,$B3,$A5,$3E,$5E,$DE,$B3,$BD,$63
	.byte $AD,$0D,$E9,$62,$31,$B8,$62,$05,$3E,$D8,$AC,$3D,$D4,$56,$B1,$EC
	.byte $0A,$D6,$1D,$2C,$45,$ED,$AB,$F1,$9B,$77,$BD,$B6,$B6,$20,$1F,$19
	.byte $AA,$7B,$CD,$ED,$A4,$07,$7E,$B8,$CE,$3C,$22,$E6,$B8,$CF,$56,$6F
	.byte $55,$13,$ED,$29,$9A,$CA,$F0,$25,$A5,$4A,$CF,$0B,$D0,$8D,$68,$8E
	.byte $4F,$14,$CD,$66,$F3,$2B,$24,$07,$7F,$38,$C0,$0F,$55,$0A,$DC,$12
	.byte $A8,$B2,$BE,$1D,$A4,$45,$AF,$7C,$9A,$42,$F0,$75,$78,$8B,$4A,$0A
	.byte $CF,$44,$9D,$A7,$76,$27,$78,$26,$D3,$BF,$64,$5C,$5F,$9F,$60,$0B
	.byte $69,$5D,$FB,$D4,$0A,$5A,$99,$EC,$F4,$19,$4C,$09,$C7,$82,$53,$0B
	.byte $30,$64,$78,$35,$2F,$61,$47,$56,$57,$E3,$34,$AD,$16,$57,$DE,$DA
	.byte $51,$6B,$2B,$DC,$5A,$7A,$EA,$44,$74,$1A,$E2,$D5,$E2,$96,$9E,$C5
	.byte $91,$1D,$06,$8A,$5A,$BC,$00,$D3,$D5,$81,$11,$D0,$68,$01,$A0,$D1
	.byte $57,$01,$DA,$7B,$4A,$DE,$43,$C9,$42,$A6,$83,$40,$2D,$5E,$A0,$D2
	.byte $27,$61,$D1,$1A,$C4,$B2,$79,$82,$20,$94,$2A,$6A,$F1,$96,$91,$5B
	.byte $5E,$4E,$2B,$86,$B1,$2C,$95,$10,$D5,$E0,$16,$9E,$B2,$AD,$11,$E4
	.byte $A0,$0B,$41,$B1,$0D,$50,$99,$91,$E4,$AD,$C9,$C9,$AE,$E5,$4A,$72
	.byte $62,$31,$C4,$93,$65,$0E,$CD,$34,$8E,$4E,$A6,$17,$8E,$A2,$99,$5C
	.byte $39,$36,$99,$E6,$3A,$8A,$67,$90,$FA,$26,$7A,$87,$07,$4C,$A6,$1C
	.byte $69,$35,$63,$8D,$26,$26,$87,$06,$49,$81,$EE,$0F,$8F,$29,$F2,$04
	.byte $27,$C8,$A1,$3E,$46,$13,$E4,$4E,$9F,$37,$EE,$FA,$C1,$B7,$03,$67
	.byte $08,$B1,$A4,$F1,$60,$A1,$C2,$F8,$34,$9E,$2C,$02,$1C,$21,$86,$93
	.byte $C5,$83,$0E,$02,$81,$A4,$F1,$60,$9D,$C0,$14,$0D,$27,$8B,$2F,$DD
	.byte $ED,$01,$07,$92,$91,$AC,$AB,$75,$95,$8A,$B2,$9D,$AB,$29,$2D,$63
	.byte $DA,$4D,$60,$79,$2A,$16,$83,$EB,$28,$59,$A0,$E7,$4A,$43,$6B,$1C
	.byte $15,$94,$C2,$70,$F9,$25,$01,$FD,$07,$66,$50,$A7,$41,$C1,$81,$5A
	.byte $F4,$B8,$0B,$85,$D2,$E2,$78,$25,$D1,$DE,$D7,$70,$E0,$88,$A9,$D0
	.byte $71,$69,$4C,$F4,$82,$27,$B8,$5C,$1C,$B6,$47,$80,$23,$1E,$D1,$5B
	.byte $93,$84,$26,$B3,$83,$EA,$2B,$72,$73,$25,$0D,$63,$B3,$65,$05,$D4
	.byte $7B,$94,$C4,$6B,$EA,$6B,$22,$75,$5E,$DA,$C8,$B1,$2F,$58,$56,$7A
	.byte $C5,$67,$5E,$2B,$A4,$5C,$3C,$95,$AF,$42,$A5,$38,$AD,$C9,$D7,$07
	.byte $53,$EA,$AB,$77,$B5,$E8,$E1,$51,$2E,$08,$CD,$C0,$23,$E8,$AA,$D4
	.byte $32,$4C,$F2,$3C,$81,$81,$E1,$32,$76,$6A,$6A,$2A,$1B,$2F,$85,$EA
	.byte $1C,$00,$FE,$1F,$11,$54,$CC,$BE,$30,$F8,$C2,$A0,$04,$3F,$2C,$82
	.byte $14,$8A,$AF,$70,$D3,$20,$51,$E0,$64,$65,$AD,$6D,$4B,$5A,$D9,$99
	.byte $55,$E4,$12,$C0,$B8,$EF,$97,$C3,$C6,$27,$63,$62,$E5,$BE,$A6,$0D
	.byte $E1,$ED,$BC,$5E,$26,$65,$FF,$EC,$02,$90,$15,$4C,$FB,$93,$8D,$55
	.byte $ED,$90,$24,$FA,$10,$77,$BE,$F0,$72,$38,$01,$B9,$53,$91,$80,$AF
	.byte $BC,$1C,$D6,$E4,$0A,$02,$0C,$F2,$18,$13,$C8,$CA,$01,$B2,$8F,$24
	.byte $08,$B9,$19,$40,$06,$31,$73,$28,$20,$BE,$2A,$F9,$7C,$98,$95,$60
	.byte $2F,$8A,$9D,$8F,$19,$BE,$6D,$90,$0B,$F6,$9D,$95,$B1,$52,$4B,$C8
	.byte $55,$C5,$4C,$8C,$AE,$81,$02,$2C,$50,$79,$5F,$8A,$0C,$C8,$F2,$BF
	.byte $14,$1E,$57,$FC,$B7,$AC,$CC,$4A,$BC,$0D,$15,$89,$6B,$CB,$39,$4D
	.byte $D4,$50,$16,$78,$81,$72,$AB,$56,$5F,$4F,$1B,$59,$00,$62,$E8,$6E
	.byte $81,$6D,$F4,$C5,$F0,$C0,$75,$24,$5D,$96,$57,$C2,$12,$26,$0B,$DF
	.byte $47,$29,$C6,$71,$50,$14,$BE,$0A,$02,$A0,$59,$2F,$86,$33,$DE,$00
	.byte $E8,$BF,$11,$A0,$35,$F4,$26,$0B,$DC,$BD,$54,$14,$BD,$88,$2F,$F7
	.byte $2E,$B3,$28,$44,$1E,$09,$02,$A7,$BA,$06,$72,$96,$64,$9F,$02,$70
	.byte $56,$EC,$BB,$27,$92,$CC,$02,$24,$80,$BB,$C8,$9D,$F2,$BA,$56,$83
	.byte $35,$72,$F1,$4E,$85,$29,$56,$BF,$C5,$0A,$57,$C2,$D0,$AD,$13,$97
	.byte $8B,$34,$28,$EA,$72,$F0,$3F,$A1,$56,$D3,$BC,$06,$D5,$2B,$8A,$74
	.byte $AC,$A1,$B5,$65,$21,$56,$53,$9D,$77,$07,$5C,$01,$2E,$89,$E0,$75
	.byte $6E,$F6,$BB,$B2,$E4,$F4,$8D,$C1,$EB,$D0,$6F,$60,$40,$1C,$F4,$9F
	.byte $AD,$D8,$42,$C1,$ED,$AA,$E8,$38,$4A,$14,$E8,$20,$0E,$7A,$43,$DB
	.byte $A9,$E0,$3E,$B8,$32,$48,$07,$28,$ED,$70,$4B,$24,$03,$95,$A5,$70
	.byte $5D,$89,$00,$E5,$06,$B3,$CC,$11,$68,$55,$2B,$82,$E8,$48,$07,$29
	.byte $9D,$70,$48,$12,$01,$CA,$9A,$E0,$A1,$84,$80,$72,$8B,$F4,$52,$62
	.byte $B1,$00,$73,$D8,$05,$AF,$77,$A1,$2D,$11,$D0,$93,$03,$F0,$1D,$FA
	.byte $41,$74,$7E,$57,$77,$05,$52,$8E,$62,$68,$09,$1A,$16,$29,$93,$F1
	.byte $80,$81,$34,$01,$FA,$22,$31,$97,$B2,$D7,$F8,$78,$13,$4F,$5A,$A9
	.byte $46,$0B,$A7,$61,$48,$4F,$D8,$52,$BF,$E1,$52,$1B,$DD,$C6,$E4,$D0
	.byte $85,$DC,$F7,$0A,$C2,$3C,$A6,$BB,$88,$13,$47,$B8,$70,$87,$D3,$71
	.byte $34,$5B,$D5,$78,$79,$8D,$DE,$A1,$BB,$D4,$20,$A6,$20,$E2,$36,$4C
	.byte $A6,$10,$AD,$C6,$53,$56,$20,$A6,$3D,$41,$AF,$70,$85,$67,$AA,$35
	.byte $A3,$D4,$EE,$2F,$0C,$A1,$31,$3A,$A2,$99,$F5,$1D,$50,$99,$93,$28
	.byte $0F,$5B,$78,$65,$09,$89,$B5,$14,$C8,$68,$EA,$84,$CA,$F6,$55,$6B
	.byte $63,$7C,$A1,$0C,$A3,$D8,$5E,$8A,$AC,$A1,$02,$36,$9D,$65,$7E,$AE
	.byte $78,$80,$41,$1A,$B5,$FB,$2B,$44,$26,$B6,$45,$62,$4E,$B8,$C4,$E0
	.byte $F8,$2E,$77,$8A,$B0,$AC,$49,$C5,$62,$4E,$77,$B7,$2E,$F1,$BD,$2D
	.byte $9E,$B3,$AC,$57,$70,$C3,$80,$CA,$E2,$7B,$A7,$C0,$16,$8E,$F9,$95
	.byte $35,$94,$CE,$B1,$F5,$15,$A5,$65,$1D,$AC,$75,$79,$4A,$55,$F5,$51
	.byte $27,$84,$F3,$D2,$BD,$D7,$07,$5C,$21,$97,$3C,$4B,$F5,$78,$DE,$96
	.byte $EE,$18,$70,$00,$76,$22,$6E,$18,$70,$5D,$A8,$A7,$CF,$0B,$B0,$DE
	.byte $40,$9C,$C0,$9B,$4F,$07,$D4,$4D,$77,$7B,$F1,$24,$13,$48,$2B,$4C
	.byte $86,$09,$99,$82,$B4,$CB,$08,$32,$FC,$99,$12,$10,$C4,$F9,$14,$65
	.byte $D4,$FA,$9D,$6B,$81,$E5,$D5,$01,$19,$75,$3E,$A4,$33,$A3,$54,$31
	.byte $97,$53,$EA,$1A,$AE,$07,$96,$0C,$B1,$24,$1D,$F3,$20,$F7,$8E,$F7
	.byte $94,$71,$45,$4F,$C2,$C2,$EB,$CB,$61,$77,$CB,$60,$0F,$28,$A8,$3C
	.byte $10,$DE,$E8,$2A,$57,$92,$10,$C3,$07,$12,$1B,$22,$8E,$8C,$30,$37
	.byte $84,$6C,$9F,$22,$7E,$C4,$37,$A5,$55,$FF,$62,$1B,$D2,$D6,$24,$83
	.byte $B8,$7A,$43,$21,$F9,$60,$B4,$FF,$2D,$87,$A3,$96,$C5,$D9,$45,$40
	.byte $F9,$F3,$E6,$DD,$8E,$7C,$F9,$F0,$18,$06,$04,$80,$90,$10,$02,$0B
	.byte $B3,$FE,$80,$8A,$65,$31,$36,$4D,$99,$80,$18,$4E,$7C,$F8,$0C,$60
	.byte $EA,$43,$9F,$BF,$35,$0E,$80,$C7,$CF,$89,$D0,$E7,$CF,$C3,$19,$2C
	.byte $44,$31,$F3,$E8,$7E,$10,$36,$9A,$97,$6B,$B5,$D9,$8B,$D4,$7C,$F9
	.byte $F9,$92,$02,$B5,$B7,$C7,$1C,$05,$7D,$80,$33,$EC,$01,$71,$DF,$15
	.byte $B1,$59,$03,$31,$29,$40,$ED,$CB,$0D,$6B,$08,$B5,$86,$B5,$86,$E0
	.byte $39,$29,$A9,$26,$A1,$FB,$F8,$B3,$22,$7C,$C1,$E1,$76,$01,$22,$C1
	.byte $3D,$F9,$8B,$E8,$D5,$00,$80,$A0,$04,$01,$0D,$4E,$C6,$E7,$73,$B8
	.byte $12,$3B,$9D,$DE,$DE,$EB,$B5,$D9,$74,$DD,$AE,$DF,$16,$E3,$80,$79
	.byte $0F,$ED,$BE,$68,$73,$86,$44,$FC,$CC,$B7,$72,$57,$6C,$56,$D1,$45
	.byte $86,$0B,$2E,$94,$08,$42,$60,$9D,$30,$74,$35,$19,$9A,$DC,$F0,$96
	.byte $1D,$0C,$13,$A1,$08,$69,$42,$CB,$61,$84,$51,$B7,$89,$D9,$2E,$E9
	.byte $30,$5E,$42,$E1,$70,$B8,$48,$48,$48,$98,$4C,$26,$2E,$2E,$0B,$45
	.byte $A2,$D5,$B5,$B5,$B1,$A1,$A1,$A3,$05,$44,$68,$68,$69,$6D,$6D,$6C
	.byte $5A,$2D,$16,$AE,$2E,$2E,$13,$09,$84,$C1,$21,$21,$21,$70,$B8,$5D
	.byte $F7,$10,$EE,$CB,$1E,$96,$27,$E2,$25,$83,$10,$62,$E0,$E0,$FE,$9F
	.byte $35,$41,$37,$7A,$BD,$01,$73,$08,$CB,$1D,$C0,$A4,$C3,$5B,$88,$B0
	.byte $5C,$12,$30,$42,$03,$A0,$E9,$A6,$9A,$8D,$40,$E4,$4E,$B7,$81,$18
	.byte $9A,$01,$B5,$C2,$42,$4C,$9C,$26,$78,$6B,$4C,$B2,$26,$1F,$5A,$60
	.byte $15,$90,$11,$AC,$6E,$46,$F1,$50,$D6,$A1,$06,$49,$0B,$2A,$D2,$63
	.byte $AB,$22,$4E,$B0,$24,$C1,$03,$19,$12,$75,$A9,$EB,$04,$23,$70,$15
	.byte $F7,$27,$56,$FF,$4A,$16,$DA,$53,$35,$9E,$4F,$01,$F5,$03,$52,$D1
	.byte $A9,$90,$74,$EA,$54,$A7,$CC,$05,$4B,$99,$92,$C7,$B1,$AA,$25,$99
	.byte $B7,$46,$6A,$89,$73,$E5,$B0,$67,$58,$ED,$19,$63,$2E,$7D,$84,$4C
	.byte $D8,$D0,$4C,$07,$4D,$3B,$08,$9A,$A6,$3D,$8C,$E7,$34,$EC,$22,$E6
	.byte $67,$48,$CC,$85,$2C,$CC,$36,$E1,$61,$CC,$C3,$68,$ED,$19,$D2,$59
	.byte $99,$0B,$D1,$1A,$18,$6D,$19,$2A,$E4,$D5,$32,$CC,$D8,$A3,$19,$35
	.byte $B8,$EE,$AD,$1A,$A6,$68,$6C,$51,$AE,$A6,$B7,$1E,$7C,$35,$5C,$35
	.byte $04,$66,$46,$3B,$AC,$EE,$4C,$DF,$45,$2E,$11,$21,$1C,$ED,$19,$B2
	.byte $67,$68,$D6,$BD,$14,$B3,$B4,$67,$5F,$4C,$0F,$AD,$55,$91,$98,$B8
	.byte $C4,$7A,$2E,$96,$E3,$19,$AB,$23,$3E,$62,$E3,$25,$67,$9E,$77,$3D
	.byte $81,$B0,$C4,$70,$30,$3C,$B7,$9F,$A0,$DB,$43,$23,$18,$C8,$CC,$7B
	.byte $FB,$E6,$A7,$A0,$B9,$F8,$99,$BE,$88,$4B,$4B,$51,$8C,$0C,$1A,$9C
	.byte $22,$4A,$94,$39,$9B,$2C,$F7,$8C,$5C,$6B,$55,$75,$64,$68,$08,$0B
	.byte $44,$71,$C7,$1E,$79,$E6,$4E,$7B,$64,$2F,$E0,$48,$C8,$D0,$06,$6F
	.byte $E3,$8F,$D1,$69,$52,$EE,$E1,$C0,$40,$C5,$C6,$31,$BF,$03,$02,$80
	.byte $B5,$03,$1C,$71,$98,$39,$AA,$46,$38,$75,$F0,$AC,$60,$63,$DF,$DF
	.byte $40,$5A,$8E,$3E,$18,$02,$54,$BD,$39,$91,$F0,$90,$1C,$D4,$8E,$06
	.byte $06,$31,$81,$81,$83,$07,$85,$01,$F8,$3D,$19,$C7,$C2,$4B,$1C,$44
	.byte $C1,$8F,$7F,$7C,$65,$01,$03,$7F,$96,$2C,$CC,$FF,$2D,$C9,$9E,$79
	.byte $88,$47,$1C,$63,$03,$07,$C6,$46,$7B,$00,$17,$E0,$27,$E8,$B9,$0F
	.byte $1A,$D1,$1A,$00,$CD,$5D,$5F,$0A,$A4,$94,$60,$E6,$09,$A0,$03,$E2
	.byte $72,$8D,$75,$19,$8E,$3A,$BA,$BE,$5A,$F7,$AF,$35,$E4,$AE,$5B,$8F
	.byte $0A,$94,$09,$F5,$A8,$E3,$23,$E1,$15,$E7,$9A,$A4,$FE,$62,$1C,$B5
	.byte $2F,$40,$67,$BE,$0B,$2A,$C8,$E3,$E1,$03,$C2,$39,$E6,$4E,$7A,$29
	.byte $6F,$72,$D4,$B3,$8C,$60,$62,$06,$AE,$AF,$96,$06,$E6,$A9,$77,$3D
	.byte $3D,$2A,$92,$02,$00,$C4,$09,$FE,$AD,$58,$8C,$08,$F6,$15,$5A,$70
	.byte $A9,$0C,$8C,$8C,$EF,$8C,$72,$C4,$5E,$9C,$C8,$C4,$44,$2E,$BE,$25
	.byte $25,$A5,$A5,$A5,$D7,$96,$08,$7E,$05,$F0,$A9,$13,$BD,$15,$52,$D5
	.byte $59,$18,$C7,$89,$13,$FC,$18,$11,$1C,$95,$07,$B1,$71,$9F,$2C,$4D
	.byte $E2,$B2,$BE,$08,$88,$8E,$4A,$98,$CD,$53,$22,$3C,$2F,$ED,$03,$C9
	.byte $6A,$FF,$83,$02,$22,$00,$BA,$5C,$FA,$35,$1B,$FB,$F1,$C7,$74,$60
	.byte $F8,$AA,$66,$21,$B4,$92,$8D,$53,$2B,$9F,$00,$5D,$D8,$87,$7A,$FC
	.byte $50,$73,$1F,$6F,$47,$D1,$CB,$85,$C9,$03,$C4,$82,$6F,$12,$74,$45
	.byte $32,$0C,$D4,$1A,$A6,$71,$67,$F0,$D5,$C0,$C5,$21,$14,$DB,$48,$1C
	.byte $6A,$99,$2F,$31,$CC,$1F,$7D,$A8,$8F,$37,$B9,$07,$B1,$51,$99,$83
	.byte $D5,$8B,$1B,$AC,$E3,$E8,$81,$9A,$70,$BB,$E3,$25,$1A,$9E,$25,$0B
	.byte $78,$45,$EE,$E5,$90,$67,$E8,$43,$80,$E0,$A5,$E9,$F4,$7D,$BF,$15
	.byte $F5,$9E,$79,$EF,$7A,$44,$78,$A1,$AE,$17,$2E,$11,$5B,$C8,$CE,$92
	.byte $23,$9E,$F7,$A4,$47,$8A,$16,$F0,$AA,$F8,$5F,$4A,$8F,$4A,$81,$0F
	.byte $66,$17,$8A,$80,$C4,$8C,$F9,$62,$C5,$CC,$C4,$3E,$1B,$BE,$02,$EC
	.byte $C7,$25,$67,$BD,$72,$CF,$86,$21,$D2,$5C,$B3,$E0,$3B,$F7,$E4,$B7
	.byte $95,$D6,$7B,$D2,$CD,$06,$5E,$7C,$24,$0D,$4F,$12,$2F,$DE,$E1,$25
	.byte $EF,$4E,$9C,$B1,$92,$F3,$1F,$81,$99,$43,$DD,$24,$73,$E1,$85,$C2
	.byte $A1,$E9,$51,$E2,$45,$FC,$2A,$CB,$97,$39,$D1,$42,$49,$86,$74,$9D
	.byte $38,$25,$65,$E2,$72,$84,$47,$05,$D3,$E8,$2C,$72,$33,$A4,$B3,$F4
	.byte $03,$3C,$56,$56,$F0,$88,$E8,$32,$E7,$3A,$20,$99,$0B,$D1,$63,$EC
	.byte $81,$B9,$8E,$83,$2F,$39,$67,$78,$33,$9C,$E6,$39,$39,$D5,$87,$5F
	.byte $9F,$A0,$D2,$81,$9C,$E4,$47,$AB,$2A,$37,$B3,$E1,$B3,$3A,$70,$AD
	.byte $88,$E6,$4E,$7A,$21,$EE,$B9,$68,$77,$39,$67,$04,$CE,$72,$E4,$3A
	.byte $F5,$D1,$F1,$28,$5E,$87,$1E,$66,$21,$2E,$43,$AA,$7A,$63,$BE,$DB
	.byte $FE,$10,$F8,$03,$7B,$C7,$13,$C8,$C4,$38,$5F,$FB,$C4,$96,$93,$B0
	.byte $9D,$ED,$8D,$87,$BA,$83,$D8,$53,$10,$96,$63,$F6,$1F,$D7,$2C,$F4
	.byte $FC,$98,$4A,$4C,$16,$CB,$5B,$38,$61,$81,$A9,$28,$59,$0E,$22,$A7
	.byte $1C,$84,$29,$6E,$D6,$B6,$D8,$3B,$37,$23,$20,$21,$6B,$72,$32,$1B
	.byte $86,$CD,$8A,$C2,$3A,$96,$B6,$D1,$A9,$21,$35,$1A,$84,$1B,$46,$A3
	.byte $50,$78,$5D,$59,$32,$31,$73,$0A,$11,$8B,$96,$B4,$C1,$9D,$B6,$31
	.byte $72,$70,$E1,$8B,$94,$89,$26,$64,$E1,$CB,$16,$0E,$1C,$39,$30,$88
	.byte $A1,$42,$84,$70,$E4,$9C,$38,$94,$E6,$AE,$C2,$29,$4E,$1C,$9D,$5A
	.byte $B8,$59,$25,$93,$87,$35,$7A,$37,$85,$1B,$1E,$88,$9A,$9C,$20,$75
	.byte $8E,$C6,$EB,$07,$12,$A5,$4B,$3C,$2A,$96,$B6,$7B,$08,$DA,$9C,$9C
	.byte $9C,$9B,$07,$2C,$58,$2D,$14,$51,$3E,$60,$CE,$49,$CD,$47,$35,$1C
	.byte $C9,$2C,$C1,$85,$30,$A1,$4D,$AB,$48,$28,$36,$B6,$DA,$50,$90,$90
	.byte $B0,$DB,$0C,$25,$07,$60,$A0,$E1,$B2,$0C,$A1,$6D,$6A,$D5,$AD,$90
	.byte $B8,$5B,$87,$61,$BB,$70,$B7,$6D,$A7,$85,$CA,$76,$DA,$D6,$D8,$6D
	.byte $B4,$E1,$86,$DB,$61,$86,$13,$B6,$CD,$6B,$76,$DA,$42,$1E,$18,$5C
	.byte $24,$10,$7D,$08,$1A,$9C,$20,$56,$1B,$6C,$60,$F0,$A0,$1A,$9C,$22
	.byte $DC,$3D,$05,$FF,$08,$BE,$5D,$F7,$0C,$30,$8D,$55,$CB,$14,$61,$87
	.byte $A0,$00,$3B,$20,$FA,$28,$86,$4D,$4E,$15,$B3,$07,$0D,$B6,$6F,$2D
	.byte $8C,$27,$0C,$1B,$C2,$78,$E1,$86,$DF,$08,$0A,$DB,$60,$B7,$86,$1D
	.byte $14,$51,$BB,$18,$28,$CC,$CC,$5F,$0B,$ED,$99,$3E,$66,$24,$E1,$82
	.byte $96,$66,$57,$66,$0A,$3A,$B5,$11,$11,$7C,$16,$B9,$2E,$A6,$48,$8E
	.byte $25,$22,$B0,$70,$8B,$E0,$E9,$AB,$51,$CC,$9E,$16,$D8,$EC,$37,$E1
	.byte $95,$3F,$0D,$B5,$6A,$D5,$D5,$82,$9F,$82,$6B,$16,$2C,$49,$C3,$9E
	.byte $26,$02,$12,$A5,$E1,$85,$C2,$40,$8B,$D0,$81,$A9,$C2,$05,$58,$38
	.byte $70,$C1,$E1,$40,$35,$38,$45,$B6,$3D,$05,$FE,$29,$67,$D2,$FB,$62
	.byte $C5,$83,$E0,$83,$96,$28,$B1,$63,$D0,$00,$94,$E1,$17,$A2,$8A,$59
	.byte $35,$38,$56,$F8,$4B,$85,$26,$0F,$0D,$EE,$6C,$58,$85,$E8,$78,$58
	.byte $B0,$73,$85,$38,$E1,$C4,$B0,$B8,$61,$D1,$45,$17,$F7,$30,$51,$32
	.byte $30,$8F,$BD,$C0,$A9,$ED,$05,$40,$A9,$EE,$3E,$64,$78,$5F,$E5,$D4
	.byte $C1,$46,$E6,$E6,$0C,$1B,$94,$89,$24,$48,$48,$4A,$CA,$4B,$36,$66
	.byte $0A,$44,$60,$D9,$49,$06,$44,$92,$5C,$DC,$DC,$A4,$12,$E1,$6D,$9E
	.byte $C3,$52,$70,$B5,$22,$49,$E1,$72,$94,$89,$2E,$52,$59,$48,$92,$6C
	.byte $D9,$48,$92,$CD,$9B,$32,$91,$23,$26,$4C,$92,$24,$E1,$7C,$B8,$46
	.byte $D3,$66,$CC,$1F,$42,$06,$A7,$08,$15,$65,$22,$43,$07,$85,$00,$D4
	.byte $E1,$16,$D9,$F4,$17,$A4,$48,$8F,$62,$FB,$66,$CD,$9C,$EE,$39,$62
	.byte $8B,$36,$7D,$00,$08,$A4,$83,$E8,$A2,$8C,$9A,$9C,$2B,$7C,$25,$B2
	.byte $93,$07,$86,$F7,$36,$6C,$B2,$F4,$3C,$2C,$D9,$48,$60,$B2,$E1,$56
	.byte $B2,$E1,$87,$45,$14,$5D,$4C,$19,$30,$61,$45,$99,$89,$3F,$33,$26
	.byte $0A,$53,$93,$3C,$35,$0B,$B3,$06,$40

; End of cartridge image.


; ---- segment 19: $0500-$0507 (8 bytes) ----
; STAGE 4 depacker config — decoded:
;   $20/$21 = $2080   input start  (seg 18 was loaded here)
;   $22/$23 = $4000   output end   → output ends in $2080..$3FFF
;   $24/$25 = $3039   input end
;   $26     = $E0     pass-selector A + B + C
;   $27     = $F1     expected sum
; This is the FIRST stage whose output stays in normal RAM (no
; bank-swap follows).  Output lands roughly $2080..$3FFF (~8 KB).
	org $0500

s19_L_0500
	.byte $80,$20,$00,$40,$39,$30,$E0,$F1

; End of cartridge image.


; ---- segment 20: $02E2-$02E3 (2 bytes) ----
; Trigger STAGE-4 decompression.
	org $02E2
	.word $0519 ; INITAD

; ---- segment 21: $4000-$4DAD (3502 bytes) ----
; STAGE-5 COMPRESSED PAYLOAD.  3502 bytes, A + B + C passes.
; Decompresses into $4000..$5FFF (8 KB) — overwriting the stale
; STAGE-1 output that's already been bank-swapped away to $C000+.
; (NOTE: the disasm shows opcode-like names below — these are
; data bytes that coincidentally form valid 6502 mnemonics when
; the recursive descent disassembler treats the first byte as
; code.  This is NOT executable; it's compressed data.  The
; --disasm-all default treats unflagged segments as code; for
; this file, only segments 0, 2, 6, 11, 16, 33 (head) and 35
; (tail $BF00) contain real instructions.)
	org $4000

s21_L_4000
	cpx $3C
	asl $935D
	lda ($AD,x)
	cmp ($D3),y
	.byte $D7,$DF,$ED,$F8,$01,$03,$05,$07,$09,$35,$5B,$5F,$7E,$8F,$BF,$FF
	.byte $40,$4D,$5C,$81,$8C,$9E,$AE,$B4,$C2,$D6,$FD,$0B,$0D,$0F,$11,$13
	.byte $15,$31,$37,$3D,$6C,$71,$7D,$90,$B8,$C0,$C8,$CF,$DB,$DD,$20,$2B
	.byte $3A,$4C,$50,$7A,$A4,$B3,$C1,$D0,$17,$19,$1B,$1D,$1F,$17,$23,$3B
	.byte $61,$6B,$7F,$95,$9D,$A6,$BC,$C5,$14,$19,$1E,$2E,$4B,$53,$73,$B2
	.byte $CD,$22,$24,$26,$28,$2A,$2C,$2E,$30,$32,$41,$52,$A7,$CB,$2D,$46
	.byte $34,$36,$38,$3A,$3C,$11,$21,$2A,$49,$9B,$B9,$3F,$41,$43,$45,$47
	.byte $49,$4B,$4D,$28,$32,$4E,$CC,$50,$52,$54,$56,$A8,$63,$58,$5A,$5C
	.byte $5E,$60,$62,$0F,$8A,$58,$74,$64,$0D,$54,$12,$48,$67,$69,$6B,$6D
	.byte $25,$60,$85,$70,$A9,$0A,$C4,$72,$74,$76,$78,$7A,$7C,$75,$7E,$80
	.byte $03,$82,$83,$85,$87,$89,$8B,$8D,$8F,$90,$44,$92,$94,$96,$97,$98
	.byte $68,$9A,$99,$9C,$9E,$A0,$56,$A2,$A4,$A6,$A8,$AA,$AC,$AE,$05,$B1
	.byte $B3,$B5,$B7,$66,$BA,$BC,$BE,$BF,$87,$78,$88,$C2,$00,$C4,$C6,$C8
	.byte $CA,$77,$CD,$CF,$D1,$D2,$D4,$D6,$D8,$DA,$DC,$DE,$E0,$E2,$5A,$80
	.byte $A0,$A2,$C3,$D2,$D5,$D9,$E5,$EE,$00,$02,$04,$06,$08,$1C,$3F,$5E
	.byte $7C,$82,$AF,$EB,$1F,$4A,$4E,$72,$83,$92,$AC,$B0,$B6,$C9,$D8,$0A
	.byte $0C,$0E,$10,$12,$14,$22,$36,$3C,$59,$6F,$7B,$8D,$A3,$BE,$C6,$CE
	.byte $DA,$DC,$1D,$26,$38,$3E,$4F,$6D,$8E,$A5,$BB,$C7,$16,$18,$1A,$1C
	.byte $1E,$20,$18,$2C,$47,$6A,$70,$8B,$96,$9F,$B5,$BD,$DE,$16,$1A,$24
	.byte $39,$51,$6E,$94,$CA,$21,$23,$25,$27,$29,$2B,$2D,$2F,$31,$33,$42
	.byte $9C,$B7,$0C,$43,$BA,$35,$37,$39,$3B,$3D,$13,$27,$2F,$15,$AB,$3E
	.byte $40,$42,$44,$46,$48,$4A,$4C,$0E,$29,$34,$0B,$4F,$51,$53,$55,$62
	.byte $01,$57,$59,$5B,$5D,$5F,$61,$63,$64,$33,$69,$AA,$65,$10,$66,$30
	.byte $97,$68,$6A,$6C,$6E,$84,$79,$6F,$9A,$02,$45,$71,$73,$75,$77,$79
	.byte $7B,$09,$7D,$7F,$81,$57,$55,$84,$86,$88,$8A,$8C,$8E,$89,$91,$65
	.byte $93,$95,$06,$07,$08,$99,$98,$9B,$9D,$9F,$A1,$86,$A3,$A5,$A7,$A9
	.byte $AB,$AD,$AF,$B0,$B2,$B4,$B6,$B8,$B9,$BB,$BD,$76,$67,$C0,$1B,$C1
	.byte $04,$C3,$C5,$C7,$C9,$CB,$CC,$CE,$D0,$91,$D3,$D5,$D7,$D9,$DB,$DD
	.byte $DF,$E1,$00,$00,$0F,$FC,$00,$00,$00,$00,$3F,$FC,$00,$00,$00,$00
	.byte $00,$0F,$FE,$00,$00,$00,$00,$03,$FF,$FF,$80,$07,$FE,$00,$3F,$FF
	.byte $C1,$3F,$C3,$FF,$E0,$18,$87,$F8,$30,$3F,$FC,$F9,$7F,$FD,$9F,$53
	.byte $3F,$9F,$FF,$BF,$EF,$D2,$33,$FE,$FD,$FF,$FF,$35,$AC,$64,$98,$8C
	.byte $2A,$E6,$8B,$E4,$B9,$25,$69,$56,$1D,$92,$E0,$09,$E1,$B0,$94,$54
	.byte $C4,$21,$27,$49,$81,$20,$49,$7F,$B4,$B0,$24,$09,$24,$C9,$3C,$22
	.byte $61,$15,$09,$C3,$41,$34,$A7,$26,$1C,$95,$25,$77,$21,$5A,$2E,$E7
	.byte $0A,$C4,$5A,$63,$96,$08,$17,$69,$9B,$AA,$37,$6B,$BB,$4E,$27,$CC
	.byte $58,$5C,$E9,$F6,$F4,$9F,$D9,$2B,$19,$4C,$EF,$9D,$05,$83,$68,$18
	.byte $D2,$6B,$64,$38,$1C,$C7,$24,$01,$C3,$61,$BA,$40,$1F,$4D,$C2,$00
	.byte $85,$39,$68,$88,$36,$81,$E0,$39,$10,$E3,$02,$11,$01,$00,$8B,$FE
	.byte $D4,$08,$04,$08,$B0,$38,$11,$C0,$0C,$3D,$3A,$41,$9B,$4E,$42,$10
	.byte $81,$37,$07,$F1,$E4,$7E,$5B,$FE,$3A,$0F,$03,$A8,$E6,$A8,$0D,$09
	.byte $A0,$DF,$90,$DF,$7D,$86,$A6,$43,$D4,$98,$A7,$EC,$63,$C2,$AF,$20
	.byte $CE,$2B,$78,$DF,$9B,$14,$69,$A0,$61,$18,$3B,$89,$A7,$B8,$56,$20
	.byte $8B,$E4,$05,$6E,$29,$50,$28,$D2,$F7,$00,$4D,$28,$34,$4E,$29,$3C
	.byte $22,$60,$FF,$E2,$0A,$25,$77,$21,$5A,$59,$73,$05,$B1,$1C,$4B,$96
	.byte $08,$17,$4B,$5A,$6C,$CB,$C5,$2E,$4B,$C5,$CF,$8B,$B4,$EA,$7F,$F3
	.byte $1C,$65,$33,$4D,$07,$F4,$7F,$F1,$87,$E3,$72,$00,$10,$D8,$32,$41
	.byte $A1,$A6,$D8,$09,$0A,$70,$72,$F8,$99,$79,$84,$32,$F3,$04,$58,$11
	.byte $C4,$88,$3D,$3A,$B4,$9B,$4E,$53,$89,$0E,$01,$36,$C7,$91,$E1,$AF
	.byte $E0,$20,$78,$1D,$87,$8C,$37,$69,$F6,$9E,$F8,$D8,$FB,$E8,$37,$7B
	.byte $86,$51,$23,$55,$4F,$1F,$64,$5F,$51,$7D,$57,$8A,$60,$5A,$AE,$AA
	.byte $A9,$9D,$53,$23,$E2,$A7,$7E,$F2,$B5,$51,$7A,$9E,$EA,$AA,$8D,$39
	.byte $8A,$09,$66,$FE,$23,$57,$4B,$C4,$EA,$57,$89,$FA,$53,$9F,$D0,$FB
	.byte $A9,$4F,$64,$63,$BB,$A7,$53,$2A,$2F,$74,$5E,$16,$A9,$8F,$AD,$32
	.byte $A3,$4C,$9E,$3A,$63,$B5,$4C,$DF,$4F,$9D,$8F,$53,$99,$AB,$1A,$B5
	.byte $D6,$A5,$6A,$31,$8F,$4A,$63,$2A,$A9,$54,$F5,$52,$94,$2C,$60,$6C
	.byte $30,$DF,$4C,$77,$55,$AD,$3E,$2F,$A3,$2A,$3D,$8E,$E8,$5C,$FE,$45
	.byte $B9,$9B,$6E,$3A,$8E,$4E,$5B,$22,$F1,$73,$F5,$AD,$47,$C8,$4B,$1F
	.byte $60,$58,$B9,$CC,$A7,$33,$7A,$16,$8C,$45,$8B,$4A,$2F,$21,$F0,$2F
	.byte $D0,$50,$5C,$7C,$37,$1E,$D4,$FE,$5D,$D3,$DB,$D9,$63,$AA,$9E,$A7
	.byte $6C,$A6,$41,$2B,$99,$28,$84,$63,$C0,$84,$BB,$92,$09,$1A,$3C,$1C
	.byte $D8,$F7,$21,$28,$CA,$36,$A9,$4D,$E7,$D4,$69,$18,$C5,$50,$48,$B0
	.byte $55,$23,$1A,$15,$09,$78,$E4,$49,$6F,$3E,$24,$61,$63,$C1,$0B,$7B
	.byte $34,$16,$2A,$EA,$CB,$0C,$36,$09,$65,$56,$DC,$05,$77,$12,$73,$83
	.byte $88,$5C,$98,$9F,$41,$C8,$EB,$27,$E3,$C3,$CE,$86,$D2,$AB,$74,$06
	.byte $ED,$69,$F4,$65,$B8,$AB,$61,$D9,$8E,$E6,$C8,$3E,$8C,$C4,$B8,$8F
	.byte $A0,$E5,$86,$2B,$93,$8B,$2C,$18,$6A,$E5,$0B,$1E,$B2,$56,$A8,$C3
	.byte $60,$2B,$6D,$D1,$40,$24,$73,$6C,$AF,$BC,$C9,$62,$15,$58,$31,$A7
	.byte $2B,$83,$1E,$17,$51,$A7,$45,$EF,$D3,$E9,$4A,$53,$1C,$A5,$31,$BB
	.byte $5C,$BA,$8A,$B7,$53,$35,$AD,$53,$95,$55,$17,$AE,$59,$95,$20,$B6
	.byte $93,$A3,$0C,$03,$32,$E2,$BA,$8E,$EC,$3C,$B7,$1A,$A3,$0D,$CC,$AA
	.byte $72,$A1,$8A,$7B,$D9,$54,$A8,$E6,$95,$8B,$74,$31,$BE,$9D,$13,$11
	.byte $71,$59,$69,$5A,$D3,$57,$0B,$61,$89,$80,$71,$96,$4E,$F5,$96,$9C
	.byte $65,$29,$88,$07,$61,$96,$D9,$94,$ED,$30,$FF,$E7,$58,$1E,$9E,$BF
	.byte $6A,$2C,$58,$E6,$A2,$B9,$75,$15,$8D,$1F,$F2,$07,$AD,$10,$FF,$1A
	.byte $65,$3F,$5A,$7D,$53,$17,$9A,$9E,$62,$5D,$4C,$A2,$B8,$BC,$29,$96
	.byte $14,$BC,$25,$31,$4A,$E9,$ED,$F4,$65,$68,$C5,$8D,$18,$98,$E3,$8C
	.byte $A9,$2B,$EC,$30,$D1,$53,$97,$33,$4F,$D2,$FF,$32,$8F,$29,$54,$F6
	.byte $A6,$5B,$56,$28,$CA,$38,$EE,$B4,$B1,$28,$F2,$E1,$6A,$54,$74,$17
	.byte $51,$8B,$8C,$A9,$8B,$9E,$62,$09,$65,$69,$CC,$32,$B4,$6B,$37,$DB
	.byte $80,$34,$9D,$8C,$65,$88,$EB,$36,$40,$0B,$5A,$09,$17,$5E,$6C,$8B
	.byte $F5,$1A,$8D,$69,$CA,$DF,$6D,$B6,$E0,$84,$4B,$DD,$5D,$12,$34,$D4
	.byte $62,$C1,$88,$24,$25,$31,$A8,$5A,$AD,$DB,$86,$8E,$9C,$A8,$B9,$81
	.byte $3B,$6C,$3B,$CA,$DA,$2A,$6D,$E6,$12,$0C,$81,$C7,$BA,$9D,$14,$3E
	.byte $31,$56,$4F,$C5,$F1,$6E,$82,$8C,$42,$D3,$B5,$3E,$CA,$D8,$74,$57
	.byte $80,$22,$5C,$91,$EF,$85,$8F,$92,$17,$CB,$43,$A1,$D6,$81,$3E,$63
	.byte $B2,$00,$C4,$AD,$3B,$67,$85,$73,$B7,$42,$57,$24,$C4,$B2,$42,$92
	.byte $21,$7C,$81,$C4,$05,$EE,$4C,$DD,$01,$06,$E9,$C5,$F5,$D6,$50,$B5
	.byte $4A,$E9,$AB,$B6,$DB,$66,$70,$49,$3B,$20,$2C,$D2,$1E,$52,$C0,$11
	.byte $01,$88,$47,$53,$8F,$A0,$82,$FC,$AD,$E5,$30,$32,$1A,$A9,$CF,$6A
	.byte $ED,$95,$C0,$5E,$C0,$AF,$E4,$C3,$12,$6E,$B8,$5B,$0C,$A5,$37,$17
	.byte $84,$87,$23,$D1,$77,$9D,$39,$01,$06,$52,$A9,$56,$05,$DC,$5E,$E3
	.byte $A2,$F8,$23,$48,$2A,$27,$9B,$B4,$15,$E6,$00,$38,$2B,$06,$B8,$21
	.byte $48,$C7,$B6,$A8,$21,$F0,$CD,$6C,$9F,$8F,$56,$53,$B6,$E3,$B7,$1D
	.byte $AD,$49,$7B,$84,$F0,$49,$7A,$15,$07,$A9,$19,$72,$E8,$2B,$7C,$AE
	.byte $D9,$94,$36,$18,$A7,$29,$94,$E7,$6F,$B7,$01,$D9,$38,$20,$2B,$5B
	.byte $BF,$28,$B0,$96,$E3,$78,$E9,$DC,$59,$4F,$6B,$1B,$34,$AA,$53,$F5
	.byte $55,$B6,$DC,$07,$53,$5B,$44,$72,$0C,$AE,$1B,$F0,$06,$82,$EA,$C8
	.byte $9F,$DC,$5E,$2F,$B0,$2E,$A2,$A3,$FB,$CE,$E5,$6D,$C4,$75,$35,$9B
	.byte $87,$23,$C7,$B7,$09,$E4,$F3,$1A,$18,$8B,$DC,$2D,$8A,$7D,$96,$05
	.byte $8D,$29,$4E,$AA,$56,$FC,$07,$47,$C3,$43,$90,$50,$DC,$13,$C8,$2F
	.byte $77,$B5,$D5,$93,$A9,$4A,$7E,$8C,$A3,$75,$95,$4E,$52,$B6,$E2,$2D
	.byte $A8,$DD,$A2,$0C,$46,$B8,$A1,$6E,$C3,$C8,$D5,$86,$54,$6E,$8F,$E8
	.byte $12,$94,$C5,$29,$5B,$6D,$C0,$39,$B1,$B1,$1D,$AA,$82,$16,$2D,$51
	.byte $D5,$91,$A5,$0B,$73,$1A,$E9,$A9,$FA,$D8,$C4,$67,$1D,$87,$40,$26
	.byte $F0,$4D,$8C,$E1,$72,$57,$9C,$A3,$19,$67,$17,$C1,$0A,$9E,$19,$0C
	.byte $61,$CA,$DD,$94,$F8,$B3,$7E,$5E,$40,$54,$39,$20,$06,$48,$4E,$8B
	.byte $98,$1D,$16,$18,$30,$DE,$75,$0A,$D0,$94,$DD,$AE,$58,$37,$04,$F1
	.byte $73,$02,$EA,$B6,$DF,$94,$56,$3A,$5E,$7C,$E1,$58,$8A,$BB,$72,$A0
	.byte $06,$91,$C3,$A9,$19,$CB,$B0,$B6,$AD,$46,$E8,$72,$B7,$D8,$5B,$F4
	.byte $79,$2F,$3C,$07,$41,$A4,$7F,$3A,$74,$16,$71,$DE,$1C,$69,$E1,$B4
	.byte $15,$4A,$D9,$95,$64,$4C,$A9,$F1,$4C,$3C,$8F,$72,$9C,$A7,$6B,$41
	.byte $4F,$C2,$12,$C1,$15,$15,$A2,$53,$E2,$BF,$B5,$3C,$6B,$A3,$C8,$11
	.byte $1E,$46,$B1,$AA,$7B,$DE,$BF,$EA,$7A,$A6,$33,$A7,$D5,$4E,$79,$13
	.byte $2E,$AA,$73,$C9,$0F,$7B,$D8,$F7,$3A,$78,$C6,$78,$C5,$8C,$65,$53
	.byte $7E,$BC,$C6,$76,$46,$79,$F5,$D7,$43,$EE,$A6,$F5,$3E,$9E,$E8,$BF
	.byte $AE,$BA,$40,$1F,$40,$E8,$CA,$0F,$4F,$3B,$8C,$B7,$E3,$2D,$FC,$F2
	.byte $62,$66,$54,$C1,$8C,$34,$A6,$EA,$F7,$19,$42,$D3,$14,$C9,$E2,$F8
	.byte $C6,$2B,$FE,$9C,$E3,$C8,$1C,$AA,$F2,$CD,$58,$D4,$F2,$83,$06,$19
	.byte $34,$3C,$8D,$05,$65,$A6,$E7,$90,$DC,$E5,$31,$94,$CD,$D5,$E5,$E1
	.byte $0D,$83,$16,$52,$B6,$17,$E4,$F2,$42,$2A,$98,$E3,$29,$87,$47,$5D
	.byte $39,$65,$3C,$89,$7A,$87,$DC,$86,$D5,$B0,$2B,$95,$B6,$E6,$5C,$BA
	.byte $89,$86,$12,$AA,$A1,$68,$7A,$F1,$13,$0C,$92,$75,$54,$A8,$28,$87
	.byte $5F,$F2,$EA,$2C,$DC,$58,$BA,$7B,$F5,$13,$28,$09,$95,$47,$93,$0A
	.byte $79,$FF,$7A,$A6,$0B,$64,$65,$05,$0B,$A7,$3B,$7D,$D9,$55,$13,$28
	.byte $36,$62,$00,$AC,$32,$80,$39,$4A,$16,$A3,$B8,$27,$88,$CA,$43,$43
	.byte $D5,$04,$EF,$BB,$19,$13,$28,$3E,$65,$08,$D9,$56,$20,$18,$68,$63
	.byte $15,$BA,$94,$E7,$04,$D4,$F0,$C4,$34,$39,$53,$84,$AB,$7A,$A8,$BE
	.byte $2F,$A8,$D1,$95,$16,$F3,$2D,$D5,$CE,$32,$DE,$D8,$E7,$31,$02,$42
	.byte $1D,$63,$77,$B0,$5F,$9F,$26,$58,$5B,$CF,$28,$47,$4F,$7B,$7B,$34
	.byte $F7,$9F,$D8,$63,$0C,$A2,$4F,$F5,$3E,$B5,$8F,$8B,$B8,$4A,$B7,$75
	.byte $47,$51,$8D,$3A,$94,$EA,$8D,$8D,$CC,$B9,$28,$FE,$DC,$5C,$E6,$3D
	.byte $E1,$46,$D1,$F0,$E0,$93,$FA,$84,$7E,$80,$19,$41,$55,$94,$CB,$23
	.byte $30,$C5,$63,$14,$C7,$E9,$0D,$AC,$A9,$DC,$7F,$E3,$AF,$8C,$4C,$A2
	.byte $B3,$FE,$F0,$62,$5C,$18,$62,$00,$2A,$90,$24,$28,$16,$37,$E9,$86
	.byte $59,$B3,$2D,$DC,$CA,$05,$65,$55,$69,$BC,$4C,$B6,$CB,$11,$4E,$72
	.byte $AA,$50,$F2,$1B,$58,$DD,$EE,$EA,$52,$A8,$FE,$C3,$E3,$4E,$3F,$B6
	.byte $46,$51,$FE,$98,$AC,$45,$31,$97,$FB,$5B,$FD,$96,$37,$1F,$53,$BC
	.byte $B3,$A7,$BC,$FF,$0E,$3C,$A3,$C6,$22,$79,$A7,$19,$66,$AC,$53,$AA
	.byte $C0,$85,$02,$C7,$D3,$05,$F9,$3C,$88,$A3,$F0,$10,$39,$8E,$A7,$D6
	.byte $8F,$D4,$B5,$65,$32,$EC,$E9,$C7,$82,$85,$95,$39,$95,$14,$EA,$8C
	.byte $74,$B1,$29,$C6,$18,$17,$6E,$73,$A6,$8A,$3F,$DA,$3D,$D1,$6F,$65
	.byte $95,$39,$86,$69,$53,$28,$2C,$65,$94,$65,$D9,$F5,$AD,$3C,$C4,$B6
	.byte $59,$5C,$7F,$52,$1E,$07,$A5,$4A,$30,$C2,$CC,$4B,$E9,$E5,$01,$39
	.byte $7F,$9E,$40,$39,$86,$C5,$D9,$4B,$2B,$1C,$E7,$42,$FE,$8F,$0F,$78
	.byte $9C,$C3,$27,$B7,$1F,$A9,$93,$96,$25,$78,$31,$2F,$07,$92,$44,$65
	.byte $05,$1C,$C9,$C7,$82,$CA,$D1,$94,$00,$CA,$0C,$C4,$C3,$5C,$0C,$40
	.byte $4D,$65,$A9,$E5,$54,$E6,$50,$29,$89,$01,$4E,$40,$0E,$B0,$F2,$A0
	.byte $31,$46,$02,$68,$E3,$C8,$9D,$FF,$51,$32,$C1,$18,$80,$14,$C5,$39
	.byte $9D,$3C,$28,$5D,$3D,$4E,$F2,$A7,$98,$9C,$C6,$58,$4B,$D6,$25,$3F
	.byte $A3,$11,$10,$C4,$4E,$28,$FC,$06,$78,$75,$87,$94,$20,$65,$51,$FF
	.byte $26,$3F,$D8,$CA,$7B,$73,$2C,$1B,$17,$E9,$F8,$49,$1E,$DE,$CB,$1E
	.byte $C1,$6A,$3F,$B8,$D3,$E9,$CA,$58,$95,$13,$28,$0D,$EF,$D6,$97,$2C
	.byte $FE,$A5,$6C,$65,$6A,$C3,$C9,$21,$32,$C8,$CF,$28,$14,$73,$4F,$30
	.byte $D7,$A7,$39,$7E,$98,$9C,$C7,$F5,$B9,$FE,$06,$5D,$B5,$2D,$3C,$10
	.byte $CB,$02,$72,$7C,$6C,$D2,$F0,$A2,$5F,$90,$DE,$BC,$28,$90,$61,$7A
	.byte $3F,$70,$78,$C1,$21,$4B,$EC,$16,$C4,$16,$08,$25,$CF,$0F,$58,$C9
	.byte $1B,$73,$C0,$6D,$CF,$01,$65,$32,$CB,$5F,$64,$B9,$E1,$F7,$3C,$3D
	.byte $79,$48,$9D,$2E,$44,$44,$DD,$36,$07,$D6,$28,$4F,$BE,$09,$FF,$AA
	.byte $96,$84,$85,$33,$8B,$2C,$68,$80,$71,$42,$0D,$5B,$FD,$F0,$62,$73
	.byte $AC,$A4,$3F,$F0,$78,$A8,$A1,$06,$EB,$28,$6B,$82,$52,$09,$86,$0E
	.byte $3F,$40,$85,$20,$D5,$BA,$C4,$24,$82,$61,$65,$27,$DF,$10,$A5,$FA
	.byte $0B,$62,$04,$44,$19,$04,$22,$0C,$82,$16,$53,$2C,$B2,$12,$77,$2C
	.byte $A4,$90,$4C,$22,$A6,$05,$16,$52,$61,$B0,$95,$CD,$08,$28,$B1,$93
	.byte $F6,$1F,$F7,$C1,$FF,$D9,$13,$D2,$54,$0A,$02,$98,$72,$7A,$01,$63
	.byte $A8,$B4,$B2,$42,$10,$60,$0C,$51,$2E,$1C,$90,$61,$AA,$CA,$49,$AC
	.byte $2E,$F1,$27,$09,$24,$2F,$9F,$94,$24,$9B,$C9,$A4,$BC,$C8,$DB,$B1
	.byte $31,$4B,$A8,$A8,$B2,$81,$93,$B3,$11,$10,$FB,$2E,$06,$DA,$6A,$96
	.byte $83,$08,$DB,$B1,$89,$24,$85,$F3,$C9,$C2,$4C,$44,$EE,$0A,$DA,$6A
	.byte $37,$5F,$61,$83,$8C,$41,$A3,$28,$46,$96,$83,$1B,$DA,$81,$39,$A6
	.byte $A9,$14,$C1,$94,$1D,$46,$DD,$86,$ED,$25,$85,$B4,$8A,$4A,$18,$30
	.byte $60,$E2,$00,$5D,$00,$A0,$17,$40,$2E,$E3,$8C,$4B,$98,$02,$E8,$05
	.byte $84,$24,$F8,$A5,$D4,$CB,$6C,$91,$4C,$24,$53,$16,$C6,$5C,$71,$24
	.byte $48,$CC,$73,$7C,$3E,$CB,$6C,$63,$20,$83,$11,$E8,$DB,$B1,$89,$EC
	.byte $D7,$0C,$59,$49,$86,$34,$2C,$69,$26,$04,$A1,$E8,$E8,$71,$81,$12
	.byte $85,$FE,$45,$CC,$00,$D7,$D9,$16,$11,$80,$D7,$F9,$03,$C3,$C8,$40
	.byte $F2,$1C,$B1,$03,$C3,$CC,$A5,$59,$4F,$B4,$43,$FC,$AB,$CC,$62,$61
	.byte $0C,$A3,$4B,$29,$16,$50,$F5,$E6,$21,$88,$00,$65,$68,$A5,$32,$88
	.byte $21,$FE,$9B,$2E,$64,$F3,$48,$08,$1E,$7D,$E1,$0C,$A3,$93,$EC,$08
	.byte $7D,$C3,$8F,$31,$4C,$10,$08,$3F,$5B,$0C,$AD,$00,$FB,$FE,$64,$C2
	.byte $38,$22,$07,$E0,$40,$00,$C8,$20,$06,$22,$43,$E5,$F5,$72,$E0,$C7
	.byte $FE,$7C,$F8,$B4,$42,$5A,$00,$07,$81,$AD,$6D,$09,$F3,$E7,$CB,$D0
	.byte $55,$F7,$0D,$0A,$D8,$9F,$BE,$7C,$BF,$12,$0C,$8D,$84,$43,$20,$52
	.byte $69,$73,$27,$DA,$D0,$CC,$45,$AC,$72,$49,$BB,$51,$C0,$04,$94,$92
	.byte $60,$38,$A2,$C0,$E4,$79,$3A,$20,$F9,$2F,$A4,$BE,$11,$34,$32,$C9
	.byte $6D,$AD,$50,$48,$03,$91,$00,$10,$CB,$E8,$44,$BB,$72,$4D,$C8,$43
	.byte $C0,$24,$AB,$EC,$81,$F6,$80,$08,$28,$24,$9B,$B4,$B5,$02,$81,$40
	.byte $2D,$08,$42,$03,$64,$86,$91,$33,$25,$EC,$89,$91,$31,$92,$5A,$00
	.byte $C7,$04,$EC,$6B,$DE,$ED,$D7,$6A,$76,$F7,$C8,$61,$07,$89,$28,$91
	.byte $25,$11,$81,$E0,$6B,$49,$B9,$29,$2F,$8B,$29,$A2,$25,$F2,$73,$10
	.byte $66,$0D,$7D,$DF,$1F,$D7,$CF,$9F,$3C,$90,$1A,$21,$09,$36,$44,$12
	.byte $04,$29,$C5,$A0,$0E,$44,$05,$92,$90,$64,$64,$C3,$63,$1F,$17,$DA
	.byte $60,$65,$FC,$72,$72,$01,$3F,$F8,$98,$7C,$3C,$D0,$0C,$1E,$97,$7A
	.byte $83,$83,$86,$B6,$1F,$B0,$07,$EF,$C6,$0E,$5B,$98,$60,$7F,$49,$99
	.byte $CB,$80,$60,$F0,$A7,$3E,$0C,$EF,$42,$86,$1C,$28,$06,$1C,$13,$37
	.byte $A3,$9C,$CB,$02,$18,$80,$CB,$64,$35,$B0,$FD,$80,$65,$06,$4E,$1F
	.byte $27,$86,$98,$D9,$A5,$2F,$7A,$E8,$E5,$C0,$3C,$B2,$55,$97,$E3,$E0
	.byte $E0,$C1,$B8,$38,$68,$37,$07,$07,$D2,$CA,$68,$02,$AC,$BF,$89,$82
	.byte $FB,$F8,$B9,$92,$20,$87,$81,$B0,$40,$04,$41,$B6,$B5,$0F,$20,$20
	.byte $84,$0F,$01,$DA,$C8,$A6,$D0,$48,$BF,$46,$48,$49,$18,$18,$70,$06
	.byte $02,$80,$12,$4D,$27,$9A,$10,$84,$07,$01,$D6,$FC,$48,$28,$32,$65
	.byte $4D,$C9,$60,$09,$1C,$D6,$1C,$41,$B0,$3A,$D7,$1B,$0C,$98,$AC,$68
	.byte $C7,$28,$F1,$43,$CC,$8F,$28,$CC,$D0,$50,$F3,$65,$C1,$E1,$24,$CB
	.byte $68,$A4,$CC,$B9,$79,$E5,$AF,$F2,$63,$E2,$2F,$BB,$71,$20,$49,$16
	.byte $21,$89,$32,$53,$68,$73,$27,$9A,$67,$3A,$FB,$99,$F7,$B3,$C9,$09
	.byte $EC,$55,$5A,$40,$99,$A5,$AC,$A2,$AE,$6C,$F3,$33,$33,$39,$E5,$E6
	.byte $13,$1F,$92,$08,$88,$DA,$32,$35,$D8,$C9,$4C,$41,$4E,$71,$93,$F4
	.byte $50,$49,$7E,$81,$CC,$A2,$92,$F0,$67,$D8,$A6,$71,$A1,$05,$25,$FA
	.byte $5E,$FD,$C2,$14,$FF,$14,$6D,$CD,$9F,$B2,$7B,$9F,$B2,$10,$FD,$91
	.byte $FB,$02,$02,$FB,$FF,$07,$E9,$88,$34,$41,$9E,$FD,$5F,$A3,$52,$62
	.byte $10,$92,$41,$11,$33,$15,$72,$ED,$CB,$6F,$6F,$2E,$48,$27,$6B,$44
	.byte $10,$84,$22,$D1,$05,$55,$FC,$32,$A5,$F9,$85,$55,$88,$49,$27,$FE
	.byte $C0,$2A,$FB,$81,$6F,$FE,$3E,$42,$13,$DC,$E2,$16,$00,$8D,$AD,$A2
	.byte $40,$E7,$11,$B5,$65,$24,$93,$FC,$F9,$E0,$40,$ED,$B5,$B7,$D8,$18
	.byte $40,$3C,$03,$13,$04,$33,$6F,$9E,$69,$DE,$69,$A4,$0C,$F0,$24,$DE
	.byte $F6,$62,$60,$A0,$67,$81,$2D,$B5,$B5,$B7,$32,$27,$B2,$F3,$18,$98
	.byte $2C,$D0,$04,$EF,$D1,$1B,$7D,$10,$0F,$9C,$49,$A4,$B3,$2A,$BF,$F4
	.byte $6B,$3E,$71,$A1,$AC,$E8,$9E,$E7,$81,$D9,$FF,$7D,$5F,$B9,$CC,$B3
	.byte $4C,$FD,$AF,$1B,$20

; End of cartridge image.


; ---- segment 22: $0500-$0507 (8 bytes) ----
; STAGE 5 depacker config — decoded:
;   $20/$21 = $4000   input start  (seg 21 was loaded here, where
;                                   stage-1's compressed data used
;                                   to live before that bank-swap)
;   $22/$23 = $6000   output end   → output ends in $4000..$5FFF
;   $24/$25 = $4DAE   input end
;   $26     = $E0     pass-selector A + B + C
;   $27     = $28     expected sum
	org $0500

s22_L_0500
	brk
	.byte $40,$00,$60,$AE,$4D,$E0,$28

; End of cartridge image.


; ---- segment 23: $02E2-$02E3 (2 bytes) ----
; Trigger STAGE-5 decompression.
	org $02E2
	.word $0519 ; INITAD

; ---- segment 24: $6000-$6C06 (3079 bytes) ----
; STAGE-6 COMPRESSED PAYLOAD.  3079 bytes, A + B + C passes.
; Decompresses into $6000..$7FFF (8 KB).  (Compressed data —
; the disassembler renders it as opcodes; ignore.)
	org $6000

s24_L_6000
	cmp $25,x
	ora s24_L_655A
	sta $87
	sty $A693
	ldy $BAB1
	.byte $BF,$C9,$D6,$DE,$E1,$EA,$F9,$00,$02,$04,$06,$08,$0A,$0C,$0E,$10
	.byte $37,$3D,$53,$61,$68,$7A,$8D,$9C,$A4,$B8,$CD,$D4,$D9,$E4,$EE,$F7
	.byte $11,$2C,$47,$72,$90,$99,$B0,$BB,$C3,$C8,$13,$15,$17,$19,$1B,$1D
	.byte $1F,$21,$23,$25,$27,$29,$3A,$4D,$81,$A0,$CF,$E0,$2A,$23,$35,$56
	.byte $64,$6E,$79,$82,$A9,$2C,$2E,$30,$32,$17,$29,$42,$46,$4F,$76,$A8
	.byte $D0,$16,$21,$34,$5F,$6F,$F8,$35,$37,$39,$3B,$3D,$3F,$41,$43,$45
	.byte $24,$2F,$51,$6C,$46,$74,$DD,$48,$4A,$4C,$4E,$32,$6A,$7E,$50,$52
	.byte $54,$56,$58,$5A,$F0,$0D,$5C,$5E,$60,$77,$60,$61,$63,$65,$67,$69
	.byte $6B,$6D,$38,$6E,$28,$78,$6F,$FC,$71,$73,$75,$77,$79,$7B,$7D,$0B
	.byte $44,$80,$82,$66,$0F,$22,$85,$86,$88,$8A,$8C,$8D,$8F,$91,$15,$94
	.byte $3F,$55,$30,$09,$96,$98,$9A,$FF,$0A,$9D,$9F,$A1,$A3,$A5,$03,$01
	.byte $06,$07,$AA,$AC,$AD,$AF,$B1,$B2,$B3,$B5,$B7,$B9,$BB,$BD,$04,$BF
	.byte $C1,$C3,$C4,$C6,$C7,$C9,$CB,$CD,$CF,$D1,$D3,$39,$5D,$7B,$86,$88
	.byte $91,$9E,$AB,$AE,$B9,$BE,$C1,$D3,$DB,$DF,$E6,$EC,$FA,$01,$03,$05
	.byte $07,$09,$0B,$0D,$0F,$1B,$3B,$4A,$5E,$62,$6D,$83,$8E,$9D,$B5,$C6
	.byte $D2,$D7,$E3,$E8,$F6,$FD,$2B,$36,$4B,$89,$94,$9B,$B4,$BC,$C7,$12
	.byte $14,$16,$18,$1A,$1C,$1E,$20,$22,$24,$26,$28,$2D,$48,$5C,$98,$CC
	.byte $D5,$FE,$19,$27,$4C,$57,$69,$75,$7D,$95,$2B,$2D,$2F,$31,$33,$1C
	.byte $3E,$43,$4E,$58,$84,$C4,$F3,$1A,$2E,$59,$6B,$F5,$34,$36,$38,$3A
	.byte $3C,$3E,$40,$42,$44,$1D,$26,$49,$63,$AA,$52,$7F,$47,$49,$4B,$4D
	.byte $12,$41,$70,$4F,$51,$53,$55,$57,$59,$B3,$5B,$25,$5D,$5F,$45,$80
	.byte $7C,$62,$64,$66,$68,$6A,$6C,$1E,$40,$1F,$33,$C0,$70,$50,$72,$74
	.byte $76,$78,$7A,$7C,$7E,$13,$7F,$81,$83,$84,$18,$3C,$0E,$87,$89,$8B
	.byte $11,$8E,$90,$92,$93,$2A,$20,$95,$54,$14,$97,$99,$0C,$9B,$9C,$9E
	.byte $A0,$A2,$A4,$A6,$A7,$10,$A8,$A9,$AB,$08,$AE,$B0,$02,$05,$B4,$B6
	.byte $B8,$BA,$BC,$BE,$31,$C0,$C2,$5B,$C5,$00,$C8,$CA,$CC,$CE,$D0,$D2
	.byte $00,$00,$00,$00,$1F,$FF,$F0,$00,$00,$00,$04,$00,$00,$FF,$FF,$FF
	.byte $00,$04,$00,$03,$FE,$00,$00,$00,$3F,$FF,$F0,$04,$3F,$C0,$FF,$F2
	.byte $7C,$1F,$FF,$10,$67,$FF,$E3,$E8,$5F,$DF,$B0,$87,$CB,$FF,$A2,$F7
	.byte $D7,$FF,$9F,$77,$FF,$CE,$66,$BB,$0D,$B2,$56,$53,$9B,$F6,$84,$B6
	.byte $BD,$95,$EC,$FF,$D8,$1F,$FC,$E8,$3B,$00,$95,$B6,$CF,$C3,$25,$30
	.byte $83,$4C,$C3,$5A,$B4,$2B,$7B,$63,$14,$60,$24,$4C,$23,$16,$01,$76
	.byte $2E,$20,$9B,$26,$01,$48,$6B,$AD,$99,$6D,$AB,$04,$12,$56,$6B,$0D
	.byte $B7,$FD,$88,$EE,$20,$8C,$1D,$D2,$1D,$3C,$8C,$E8,$18,$3B,$C1,$46
	.byte $B0,$08,$DA,$9B,$80,$D1,$AF,$20,$71,$00,$6D,$D8,$19,$AD,$6D,$E6
	.byte $FC,$03,$AB,$94,$E6,$13,$E5,$82,$9B,$0D,$5D,$9F,$92,$D9,$2F,$84
	.byte $60,$67,$A4,$BD,$88,$C6,$18,$6B,$80,$B3,$A6,$C6,$F9,$EB,$D2,$5E
	.byte $20,$80,$0C,$F5,$AD,$7A,$D7,$AD,$42,$F9,$EB,$E1,$89,$4E,$8B,$07
	.byte $A3,$35,$A3,$35,$ED,$82,$06,$FA,$E0,$12,$F0,$1B,$60,$0F,$6C,$EB
	.byte $6B,$D7,$A3,$0C,$33,$5A,$3F,$D8,$42,$F6,$C1,$04,$E0,$58,$02,$C6
	.byte $3A,$2C,$C9,$78,$81,$00,$10,$80,$2D,$B4,$DB,$88,$20,$8C,$1D,$6C
	.byte $86,$85,$98,$EA,$27,$19,$AD,$B8,$1B,$37,$60,$C2,$29,$5D,$86,$B4
	.byte $69,$08,$E8,$B6,$80,$CC,$D6,$63,$AB,$94,$E6,$11,$C7,$E4,$06,$AD
	.byte $0B,$49,$64,$2E,$3E,$DB,$18,$9A,$68,$C3,$18,$48,$58,$18,$6B,$3F
	.byte $60,$EE,$99,$62,$08,$03,$5A,$74,$89,$46,$B4,$C3,$46,$33,$6C,$60
	.byte $EC,$4C,$F6,$31,$96,$35,$CE,$81,$A3,$5A,$68,$D6,$00,$21,$18,$7C
	.byte $23,$08,$4C,$22,$CE,$EC,$43,$A3,$8E,$68,$63,$09,$0A,$C6,$87,$48
	.byte $46,$13,$B1,$C7,$18,$36,$22,$E6,$84,$25,$90,$0D,$E1,$21,$BC,$85
	.byte $DC,$A7,$20,$71,$F6,$84,$08,$40,$13,$08,$1C,$71,$AC,$7E,$57,$C7
	.byte $C2,$6C,$39,$E9,$11,$86,$1A,$35,$B4,$D6,$1B,$42,$87,$26,$4A,$F9
	.byte $F5,$C3,$69,$D9,$99,$D0,$76,$06,$61,$66,$4B,$63,$00,$D8,$10,$E7
	.byte $CF,$84,$30,$33,$25,$7A,$30,$CD,$06,$F8,$82,$1D,$F3,$A1,$99,$97
	.byte $1B,$46,$B8,$06,$06,$71,$D2,$14,$34,$86,$AC,$96,$3C,$DD,$72,$AD
	.byte $E5,$3E,$77,$1A,$6B,$8F,$B5,$A8,$46,$30,$06,$B0,$49,$0B,$B0,$12
	.byte $63,$B0,$63,$5E,$63,$21,$18,$C0,$18,$D7,$98,$61,$26,$3B,$06,$38
	.byte $B7,$3B,$9D,$83,$48,$47,$03,$2B,$D9,$9A,$85,$98,$E0,$7B,$B6,$6E
	.byte $53,$9D,$E9,$D2,$23,$B6,$C9,$23,$DF,$4A,$DA,$4B,$2F,$B8,$87,$01
	.byte $75,$A3,$F2,$FB,$80,$D4,$2D,$0A,$5F,$76,$1A,$DB,$04,$E2,$1D,$6C
	.byte $AD,$BB,$2B,$B0,$49,$74,$EA,$2C,$2D,$B7,$12,$4E,$06,$2F,$79,$1D
	.byte $E4,$64,$18,$38,$3A,$A9,$05,$0C,$56,$AA,$3D,$C2,$A9,$27,$40,$F2
	.byte $A7,$D8,$5A,$13,$01,$B6,$1A,$C5,$8E,$C6,$76,$35,$A7,$01,$4F,$1F
	.byte $6C,$71,$BD,$90,$23,$7A,$60,$21,$35,$B2,$5E,$9A,$6C,$E3,$3A,$A7
	.byte $B1,$C6,$6E,$94,$8E,$EF,$25,$7C,$3D,$9A,$30,$1A,$9A,$40,$E5,$33
	.byte $61,$B2,$4D,$E2,$D8,$31,$61,$EE,$CC,$05,$D0,$C8,$1E,$12,$0F,$97
	.byte $75,$F0,$47,$01,$41,$37,$8A,$7B,$FC,$75,$6F,$DF,$93,$E0,$EA,$72
	.byte $17,$07,$83,$45,$6A,$6A,$DE,$05,$EE,$99,$89,$03,$E3,$C1,$ED,$27
	.byte $C2,$66,$CF,$BF,$83,$45,$84,$F8,$4F,$C7,$16,$8B,$71,$D5,$A7,$45
	.byte $22,$7E,$3F,$75,$F5,$C2,$9B,$F1,$6E,$39,$61,$D8,$01,$D6,$26,$FE
	.byte $D2,$79,$60,$A6,$2D,$EF,$9F,$3B,$20,$1B,$09,$00,$F1,$66,$3D,$AA
	.byte $66,$01,$65,$BB,$ED,$9B,$F1,$04,$12,$6B,$AF,$FF,$73,$78,$54,$CB
	.byte $DE,$30,$C3,$48,$7E,$AA,$BF,$E9,$F2,$8F,$A7,$FF,$C0,$36,$28,$00
	.byte $26,$8D,$D0,$CD,$75,$65,$86,$F1,$E0,$41,$05,$29,$0C,$3D,$F4,$D7
	.byte $4F,$C5,$C5,$10,$2C,$6B,$7C,$1E,$DF,$06,$B7,$83,$DB,$C9,$D6,$F1
	.byte $6D,$BD,$01,$5B,$ED,$2E,$1F,$2B,$7E,$FA,$DF,$BD,$B7,$C1,$44,$D7
	.byte $19,$3F,$F7,$98,$A5,$7B,$C2,$B4,$AF,$78,$2E,$57,$A7,$86,$22,$05
	.byte $C6,$B5,$FE,$0F,$6B,$FC,$1A,$D7,$F0,$7B,$5F,$C9,$D6,$BF,$8B,$6D
	.byte $7F,$40,$56,$BF,$DA,$5C,$1F,$F2,$B5,$FF,$7D,$6B,$FE,$F6,$D7,$F8
	.byte $28,$8A,$CC,$6C,$7F,$8D,$0A,$EA,$D9,$61,$A2,$6B,$8D,$0A,$2E,$84
	.byte $00,$3A,$B1,$59,$8D,$35,$8B,$0A,$44,$95,$5E,$70,$A8,$91,$56,$43
	.byte $35,$8A,$26,$A6,$19,$15,$66,$36,$2C,$A2,$27,$C2,$2E,$65,$64,$0E
	.byte $B2,$F0,$68,$A0,$59,$B2,$F4,$8C,$80,$6A,$2F,$97,$7A,$B8,$7A,$18
	.byte $3B,$CA,$0A,$F6,$5E,$74,$04,$5F,$D5,$E5,$04,$0D,$3B,$3D,$5E,$50
	.byte $57,$0F,$43,$15,$E0,$CF,$57,$14,$3E,$C3,$2E,$0C,$88,$66,$C7,$28
	.byte $45,$AC,$BB,$03,$CC,$BB,$0C,$B3,$1F,$C3,$61,$94,$74,$77,$AB,$B6
	.byte $21,$80,$C8,$32,$CB,$B1,$24,$79,$40,$18,$57,$72,$81
s24_L_655A
	.byte $47,$AB,$A1,$85,$9B,$29,$BC,$08,$D0,$93,$A4,$7F,$8E,$E9,$A6,$83
	.byte $A3,$A3,$BC,$D6,$16,$9A,$74,$DA,$61,$86,$1A,$26,$FA,$EA,$91,$26
	.byte $BA,$EB,$EE,$3D,$7B,$DF,$5D,$7E,$BA,$B7,$5C,$CC,$0B,$B7,$5D,$7E
	.byte $79,$9D,$66,$DF,$AE,$B9,$9A,$C3,$3A,$BA,$43,$5D,$E5,$67,$4C,$E4
	.byte $86,$02,$14,$9A,$B5,$AD,$35,$A0,$1D,$34,$D3,$BA,$8D,$D7,$5D,$D3
	.byte $4F,$A6,$83,$69,$81,$81,$71,$B4,$D3,$E1,$81,$D6,$63,$7D,$34,$C0
	.byte $D6,$19,$D5,$CE,$8B,$CE,$9A,$4A,$CE,$99,$C3,$A6,$02,$11,$DD,$06
	.byte $18,$6F,$FE,$1F,$E1,$35,$C3,$FC,$39,$AF,$9F,$F9,$CA,$4E,$B5,$AC
	.byte $88,$22,$24,$7C,$60,$84,$8C,$88,$28,$FA,$C1,$06,$18,$60,$96,$74
	.byte $19,$13,$00,$30,$47,$41,$82,$05,$CE,$99,$3C,$10,$20,$C1,$11,$04
	.byte $0B,$91,$22,$08,$11,$12,$24,$78,$20,$55,$54,$08,$11,$C0,$F0,$3A
	.byte $7B,$C8,$91,$8C,$D6,$96,$56,$19,$D2,$10,$46,$11,$46,$30,$52,$B3
	.byte $A8,$B8,$89,$AC,$A4,$08,$10,$87,$5B,$F9,$B0,$C2,$82,$11,$22,$6B
	.byte $50,$20,$28,$CD,$63,$C2,$79,$59,$D1,$46,$68,$88,$20,$54,$61,$00
	.byte $47,$91,$23,$53,$47,$40,$02,$9A,$A3,$A8,$55,$06,$08,$14,$D8,$77
	.byte $17,$10,$30,$E3,$8C,$EA,$2A,$61,$86,$12,$6A,$91,$23,$73,$CC,$78
	.byte $7B,$3D,$75,$9B,$0E,$FB,$3C,$7B,$56,$8F,$24,$D4,$7B,$B1,$AE,$79
	.byte $E7,$AB,$07,$41,$A4,$30,$03,$D4,$E8,$33,$78,$5F,$33,$CF,$33,$27
	.byte $ED,$4D,$E2,$21,$A4,$48,$93,$EB,$A9,$C2,$0B,$93,$5A,$75,$81,$D2
	.byte $51,$E3,$5A,$59,$59,$BC,$41,$73,$78,$FC,$74,$84,$7B,$59,$59,$D4
	.byte $5C,$90,$D6,$52,$35,$34,$10,$CF,$39,$B0,$C2,$82,$24,$48,$6B,$50
	.byte $DD,$47,$8D,$63,$CD,$F2,$B3,$A2,$89,$D0,$57,$F3,$47,$5B,$BE,$91
	.byte $25,$CD,$64,$F4,$89,$35,$9A,$B9,$D4,$2A,$E7,$42,$EC,$9E,$DA,$0A
	.byte $FC,$99,$24,$78,$82,$7F,$60,$55,$70,$2C,$69,$C0,$4B,$AC,$D9,$C3
	.byte $C6,$FC,$1A,$8B,$FF,$CF,$E7,$24,$7B,$82,$C2,$60,$B0,$22,$48,$A9
	.byte $0C,$47,$08,$2B,$4B,$22,$E2,$5B,$10,$9D,$3E,$2F,$88,$BF,$8E,$0E
	.byte $4D,$71,$C1,$CF,$D3,$F6,$D2,$07,$62,$F4,$D1,$67,$E2,$E8,$17,$F1
	.byte $3B,$8E,$4C,$43,$D1,$A8,$DD,$41,$14,$23,$FD,$29,$22,$54,$A9,$71
	.byte $3F,$46,$A1,$D4,$B8,$62,$7F,$88,$EA,$57,$4E,$92,$BB,$0D,$46,$4C
	.byte $C4,$77,$FC,$44,$E4,$50,$8E,$83,$46,$9C,$8A,$A0,$EA,$F8,$81,$3A
	.byte $97,$0C,$0E,$B0,$46,$6B,$0D,$1A,$88,$58,$4E,$92,$1D,$5C,$F4,$07
	.byte $34,$C0,$FD,$2A,$5E,$95,$2C,$EC,$74,$A8,$D4,$28,$C4,$51,$FA,$2A
	.byte $84,$55,$0A,$11,$4E,$99,$09,$C9,$C7,$50,$C1,$C2,$62,$85,$04,$C1
	.byte $C3,$59,$39,$39,$38,$EB,$76,$75,$74,$EF,$E1,$69,$C9,$DB,$A5,$10
	.byte $BF,$CE,$A2,$D5,$0A,$3F,$C4,$9A,$3A,$8A,$26,$8D,$6A,$4A,$09,$83
	.byte $83,$84,$C5,$1F,$CA,$CE,$95,$C4,$D5,$21,$5A,$AC,$9A,$4D,$FD,$44
	.byte $13,$13,$13,$74,$A3,$F4,$73,$47,$4C,$A7,$5B,$B3,$A8,$AD,$3B,$17
	.byte $14,$A8,$2A,$31,$0C,$20,$CE,$81,$84,$69,$C8,$C2,$08,$EA,$23,$95
	.byte $A5,$3A,$84,$A8,$35,$C1,$54,$23,$4B,$F9,$34,$9A,$AB,$15,$A9,$1D
	.byte $20,$35,$08,$D1,$9D,$41,$14,$28,$46,$95,$2A,$53,$5B,$98,$1D,$63
	.byte $18,$45,$CC,$63,$01,$10,$5D,$B9,$DE,$2B,$30,$09,$B7,$30,$B6,$D2
	.byte $E7,$96,$3C,$DC,$3F,$FB,$87,$01,$2E,$A1,$86,$E4,$84,$19,$23,$84
	.byte $87,$4C,$15,$D1,$4C,$4D,$14,$C5,$25,$73,$88,$BB,$62,$0C,$44,$41
	.byte $DB,$22,$CD,$06,$3E,$61,$03,$4F,$D2,$07,$7E,$9A,$3A,$06,$07,$E6
	.byte $8E,$B6,$0A,$E7,$03,$0C,$7A,$1F,$1E,$95,$86,$48,$E4,$81,$DC,$24
	.byte $95,$87,$83,$F6,$12,$B0,$D2,$8F,$A5,$38,$0C,$03,$F4,$15,$9A,$07
	.byte $3A,$65,$45,$FF,$86,$1D,$E1,$FC,$E5,$61,$E7,$0F,$DE,$42,$0E,$01
	.byte $34,$0F,$1C,$71,$8A,$4D,$46,$0E,$0E,$0E,$E4,$A6,$07,$80,$4D,$07
	.byte $1C,$71,$C3,$8C,$2D,$E0,$A4,$D5,$06,$48,$8B,$2C,$06,$8A,$48,$1F
	.byte $CD,$39,$C4,$EC,$FF,$F4,$13,$81,$54,$91,$E3,$48,$47,$03,$40,$00
	.byte $71,$7F,$DA,$C6,$BA,$A0,$F4,$45,$FA,$79,$59,$02,$81,$20,$91,$6A
	.byte $9B,$E8,$29,$34,$A8,$2D,$65,$AC,$BA,$7F,$D3,$4D,$3A,$0A,$42,$C8
	.byte $14,$D6,$5B,$7C,$B2,$CA,$D9,$0B,$2B,$7F,$3A,$87,$B0,$C8,$87,$1C
	.byte $84,$B1,$2C,$48,$48,$6D,$B6,$3B,$62,$78,$9E,$3A,$4C,$9B,$4D,$26
	.byte $EE,$44,$1F,$C6,$FC,$FC,$28,$29,$34,$E3,$B2,$06,$97,$90,$35,$3A
	.byte $27,$A3,$C3,$0C,$3C,$84,$89,$FF,$C8,$51,$34,$D7,$7E,$46,$EB,$AE
	.byte $CD,$74,$CE,$BA,$EF,$05,$92,$B7,$2C,$81,$7F,$6E,$44,$13,$AD,$E2
	.byte $FB,$F6,$18,$61,$11,$10,$75,$D4,$B2,$D8,$46,$E9,$04,$83,$02,$81
	.byte $22,$12,$24,$23,$C2,$6B,$57,$5D,$3A,$02,$05,$86,$08,$DD,$C9,$4C
	.byte $9C,$F0,$E9,$BF,$E4,$F0,$8B,$C2,$2F,$32,$53,$27,$29,$91,$53,$22
	.byte $A6,$43,$90,$E8,$E8,$EB,$3E,$20,$88,$23,$B7,$03,$A0,$65,$D7,$1C
	.byte $D3,$44,$C9,$86,$E8,$E4,$0D,$BB,$8E,$0A,$0A,$3F,$3F,$0B,$F9,$0B
	.byte $4A,$AF,$91,$09,$09,$0A,$9E,$5F,$E4,$22,$F2,$CB,$23,$A2,$B4,$BB
	.byte $F9,$0B,$5A,$AF,$21,$65,$D1,$9D,$2F,$7C,$AD,$44,$ED,$A9,$D5,$64
	.byte $8E,$6F,$E4,$25,$F7,$1C,$67,$B3,$D9,$EE,$2A,$7C,$84,$E6,$5D,$C7
	.byte $0A,$A2,$A8,$AA,$71,$59,$35,$F4,$C2,$DB,$66,$BC,$D0,$BF,$EE,$0B
	.byte $8B,$8B,$95,$45,$58,$20,$E0,$01,$86,$1C,$00,$3C,$A4,$05,$F2,$B2
	.byte $6B,$6A,$9F,$B5,$38,$1A,$26,$65,$F2,$FF,$90,$83,$E4,$B0,$79,$AE
	.byte $B3,$5A,$A6,$83,$CA,$DC,$89,$CE,$64,$E0,$AB,$2C,$94,$B6,$FD,$CC
	.byte $19,$FA,$60,$E7,$EE,$76,$7E,$9C,$EA,$EE,$B9,$A3,$AE,$79,$B8,$29
	.byte $BE,$42,$BD,$CA,$96,$E5,$49,$48,$56,$2B,$73,$72,$A4,$A4,$A9,$2D
	.byte $0E,$38,$E4,$D2,$96,$E5,$C7,$26,$F6,$A6,$C3,$4D,$34,$1D,$1D,$D1
	.byte $F9,$D1,$41,$41,$44,$68,$C5,$25,$76,$8A,$5A,$29,$37,$17,$FF,$E5
	.byte $92,$92,$90,$EF,$FE,$DB,$45,$82,$CC,$26,$E5,$58,$61,$CA,$E0,$05
	.byte $4C,$80,$BC,$A6,$B6,$A5,$67,$35,$C4,$D3,$5F,$20,$72,$19,$5F,$07
	.byte $90,$3E,$59,$6F,$77,$AA,$C5,$25,$60,$AD,$C1,$51,$52,$2A,$15,$0A
	.byte $9C,$71,$C2,$DE,$2A,$15,$0A,$8B,$79,$AD,$54,$2A,$2D,$07,$4A,$A2
	.byte $A4,$EB,$74,$9A,$AA,$8A,$B1,$41,$41,$47,$E0,$C3,$0E,$D8,$15,$A2
	.byte $96,$DB,$86,$12,$07,$47,$2B,$54,$EE,$55,$2A,$99,$0B,$88,$B0,$81
	.byte $33,$81,$B6,$73,$0C,$E0,$6D,$9C,$08,$25,$89,$36,$72,$18,$A3,$78
	.byte $5D,$B6,$9B,$42,$0E,$D0,$83,$B4,$DA,$17,$6D,$E4,$50,$43,$28,$33
	.byte $E3,$1C,$C7,$1C,$DD,$0E,$44,$A3,$90,$F0,$E2,$A4,$71,$26,$E2,$0D
	.byte $B8,$45,$DC,$4D,$9D,$AF,$86,$6C,$AF,$8B,$95,$99,$83,$A1,$41,$B8
	.byte $84,$5D,$5E,$CC,$C5,$25,$FF,$8B,$90,$A7,$61,$10,$8A,$20,$E0,$FC
	.byte $2E,$1A,$96,$58,$E1,$37,$FB,$DF,$9A,$CA,$30,$DD,$B2,$0F,$A7,$AB
	.byte $36,$59,$C4,$A8,$00,$C2,$28,$A7,$2A,$15,$0E,$23,$DB,$A2,$6A,$90
	.byte $92,$C7,$BB,$59,$80,$12,$6B,$90,$F4,$A8,$22,$83,$18,$C5,$A4,$B9
	.byte $22,$01,$0A,$7F,$F9,$E7,$86,$18,$41,$60,$A4,$88,$BB,$82,$A0,$5D
	.byte $3E,$5D,$ED,$B2,$8D,$E0,$41,$E7,$6A,$03,$84,$44,$A8,$8C,$57,$1A
	.byte $99,$57,$72,$52,$58,$6C,$34,$80,$22,$B2,$69,$50,$2F,$2F,$B8,$82
	.byte $05,$73,$5A,$42,$91,$48,$5A,$5F,$CB,$74,$3C,$9E,$6B,$49,$9E,$2E
	.byte $28,$F2,$52,$F0,$40,$A8,$18,$49,$77,$98,$0C,$8B,$D6,$A2,$D2,$FE
	.byte $5B,$90,$68,$C2,$84,$86,$38,$38,$48,$48,$5E,$08,$12,$E6,$00,$D2
	.byte $C7,$A1,$10,$BE,$6C,$D7,$6F,$4A,$81,$95,$7B,$E5,$53,$F9,$7A,$68
	.byte $9F,$D5,$3A,$EB,$AC,$96,$4C,$36,$16,$88,$A0,$0C,$6F,$19,$16,$1A
	.byte $E3,$FC,$65,$D3,$04,$98,$E5,$DC,$42,$01,$2C,$4B,$F0,$E2,$25,$FF
	.byte $C6,$68,$41,$0F,$8F,$B8,$8D,$07,$50,$58,$B5,$27,$CD,$F8,$87,$4A
	.byte $F5,$9A,$CA,$38,$A5,$ED,$02,$0C,$2C,$89,$01,$F3,$37,$8C,$81,$9A
	.byte $13,$A8,$13,$42,$02,$A8,$45,$24,$4B,$FD,$DA,$5A,$5C,$BF,$54,$39
	.byte $63,$8A,$82,$05,$8E,$A8,$20,$3F,$B5,$A7,$55,$34,$23,$7B,$7B,$48
	.byte $11,$BC,$83,$37,$00,$25,$D0,$CD,$12,$4A,$3E,$5D,$68,$8D,$10,$E8
	.byte $61,$39,$D0,$C7,$4B,$E6,$10,$DC,$EA,$25,$35,$DF,$9A,$D0,$39,$80
	.byte $4A,$21,$AD,$5E,$D1,$25,$D6,$BC,$2C,$77,$85,$F8,$58,$4C,$16,$04
	.byte $49,$15,$21,$88,$E1,$05,$69,$64,$5C,$4B,$62,$13,$A7,$D2,$C9,$F3
	.byte $74,$D2,$2B,$38,$46,$99,$C4,$98,$67,$2A,$A3,$7C,$EC,$10,$F7,$E4
	.byte $E2,$FA,$6E,$B3,$6D,$CE,$0E,$80,$55,$66,$85,$31,$7B,$32,$F2,$C9
	.byte $95,$59,$A6,$0D,$14,$CB,$D6,$A5,$F4,$D9,$90,$83,$F0

; End of cartridge image.


; ---- segment 25: $0500-$0507 (8 bytes) ----
; STAGE 6 depacker config — decoded:
;   $20/$21 = $6000   input start  (= where seg 24 was loaded)
;   $22/$23 = $8000   output end   → output ends in $6000..$7FFF
;   $24/$25 = $6C07   input end
;   $26     = $E0     pass-selector A + B + C
;   $27     = $48     expected sum
	org $0500

s25_L_0500
	brk
	.byte $60,$00,$80,$07,$6C,$E0,$48

; End of cartridge image.


; ---- segment 26: $02E2-$02E3 (2 bytes) ----
; Trigger STAGE-6 decompression.
	org $02E2
	.word $0519 ; INITAD

; ---- segment 27: $8000-$91B2 (4531 bytes) ----
; STAGE-7 COMPRESSED PAYLOAD.  4531 bytes, B + C passes.
; Decompresses into $8000..$9FFF (8 KB) — that is where the main
; program entry $8464 lives after decompression (the bytes here
; will not be those instructions; they're the COMPRESSED form).
; LZSS escape byte for pass B is $47 (the first byte $4000 here).
	org $8000

s27_L_8000
	.byte $47,$35,$35,$04,$00,$08,$87,$00,$00,$00,$5A,$92,$A7,$1A,$11,$35
	.byte $06,$00,$42,$01,$35,$04,$00,$06,$3B,$00,$B3,$00,$00,$74,$6C,$74
	.byte $06,$38,$72,$0E,$B4,$46,$98,$3A,$D2,$E4,$0E,$47,$04,$0B,$7A,$7C
	.byte $00,$00,$78,$78,$35,$04,$00,$78,$78,$00,$00,$80,$82,$35,$BE,$00
	.byte $FC,$3F,$F0,$0F,$F0,$03,$C0,$03,$C0,$00,$47,$04,$02,$F0,$47,$05
	.byte $06,$C0,$00,$C0,$03,$F0,$03,$F0,$0F,$FC,$3F,$FF,$FF,$47,$0A,$20
	.byte $30,$00,$30,$00,$FC,$47,$05,$06,$47,$16,$20,$0C,$00,$0C,$00,$3F
	.byte $47,$05,$06,$47,$16,$20,$03,$00,$03,$00,$0F,$C0,$47,$04,$06,$47
	.byte $16,$20,$47,$06,$17,$47,$04,$06,$47,$17,$20,$47,$09,$81,$47,$17
	.byte $20,$47,$09,$81,$47,$17,$20,$47,$05,$81,$47,$04,$06,$47,$0C,$20
	.byte $01,$40,$05,$90,$06,$64,$15,$A4,$16,$A9,$19,$A9,$16,$AA,$0A,$A9
	.byte $16,$AA,$19,$A9,$16,$A9,$15,$A4,$06,$64,$05,$90,$01,$40,$00,$00
	.byte $47,$0A,$20,$49,$A9,$46,$AA,$02,$A9,$46,$AA,$49,$47,$17,$20,$51
	.byte $A9,$52,$AA,$40,$A9,$52,$AA,$51,$47,$17,$20,$58,$A9,$54,$AA,$50
	.byte $29,$54,$AA,$58,$47,$17,$20,$5A,$29,$56,$2A,$58,$09,$56,$2A,$5A
	.byte $29,$47,$16,$20,$59,$89,$56,$8A,$5A,$01,$56,$8A,$59,$89,$47,$17
	.byte $20,$A1,$56,$A2,$5A,$80,$56,$A2,$59,$A1,$47,$17,$20,$A8,$56,$A8
	.byte $5A,$A0,$56,$A8,$59,$A8,$47,$0C,$20,$39,$36,$34,$31,$2E,$2B,$29
	.byte $26,$24,$21,$1F,$1C,$1A,$18,$16,$14,$12,$10,$0E,$0C,$0B,$09,$08
	.byte $07,$06,$05,$04,$03,$03,$35,$06,$02,$03,$03,$04,$05,$06,$07,$08
	.byte $09,$0B,$0C,$0E,$10,$12,$14,$16,$18,$1A,$1C,$1F,$21,$24,$26,$29
	.byte $2B,$2E,$31,$33,$36,$39,$35,$05,$00,$47,$84,$6E,$01,$00,$00,$47
	.byte $04,$04,$01,$47,$04,$02,$47,$04,$03,$01,$00,$35,$04,$47,$06,$04
	.byte $47,$04,$0C,$47,$04,$03,$47,$06,$1F,$00,$47,$06,$2E,$35,$84,$00
	.byte $A9,$00,$8D,$2F,$02,$85,$00,$8D,$00,$D4,$A8,$B9,$00,$59,$99,$B8
	.byte $5A,$88,$D0,$F7,$B9,$00,$5A,$99,$B8,$5B,$C8,$C0,$B8,$D0,$F5,$78
	.byte $A0,$00,$8C,$0E,$D4,$A9,$FE,$8D,$01,$D3,$A2,$4E,$A9,$C0,$84,$C4
	.byte $86,$C5,$84,$C6,$85,$C7,$A2,$0B,$A0,$00,$B1,$C4,$91,$C6,$88,$D0
	.byte $F9,$E6,$C5,$E6,$C7,$CA,$D0,$F0,$A9,$FF,$8D,$01,$D3,$A9,$40,$8D
	.byte $0E,$D4,$58,$A9,$00,$8D,$44,$02,$A0,$64,$A2,$84,$84,$02,$86,$03
	.byte $A9,$02,$85,$09,$A2,$00,$8E,$5F,$10,$8E,$60,$10,$E8,$86,$00,$20
	.byte $10,$27,$A9,$80,$85,$ED,$A9,$00,$85,$F8,$85,$F0,$85,$EE,$20,$FE
	.byte $92,$78,$A9,$00,$8D,$C6,$02,$8D,$C5,$02,$8D,$C4,$02,$8D,$C8,$02
	.byte $8D,$16,$D0,$8D,$17,$D0,$8D,$18,$D0,$8D,$19,$D0,$8D,$1A,$D0,$8D
	.byte $47,$07,$7D,$A0,$00,$A2,$C0,$A9,$4E,$47,$28,$7F,$5F,$10,$8D,$60
	.byte $10,$20,$A0,$0F,$A9,$40,$8D,$D3,$87,$A9,$00,$A2,$0A,$9D,$18,$6F
	.byte $CA,$10,$FA,$85,$98,$85,$9A,$85,$9D,$A2,$FF,$86,$8D,$86,$97,$86
	.byte $99,$86,$9B,$8E,$73,$6F,$8E,$74,$6F,$E8,$8E,$5F,$6F,$8E,$60,$6F
	.byte $8E,$2F,$02,$8E,$00,$D4,$8E,$C8,$02,$8E,$1A,$D0,$8E,$6D,$6F,$8E
	.byte $6E,$6F,$86,$EF,$86,$B1,$A0,$00,$A2,$B4,$84,$BE,$86,$BF,$A9,$03
	.byte $85,$C0,$A0,$00,$A2,$00,$BD,$00,$82,$91,$BE,$E8,$A5,$BE,$18,$69
	.byte $01,$85,$BE,$A5,$BF,$69,$00,$85,$BF,$47,$13,$13,$A9,$00,$91,$BE
	.byte $47,$0D,$11,$E0,$00,$D0,$C5,$C6,$C0,$10,$BD,$A0,$80,$A2,$B5,$47
	.byte $05,$4F,$02,$85,$C1,$A2,$80,$A5,$C1,$47,$04,$55,$B1,$BE,$4A,$91
	.byte $BE,$C8,$B1,$BE,$6A,$47,$08,$06,$C6,$C0,$D0,$E9,$47,$04,$3E,$03
	.byte $47,$08,$3E,$CA,$D0,$D5,$A5,$C1,$18,$69,$02,$85,$C1,$C9,$08,$D0
	.byte $C8,$A0,$00,$A2,$BA,$47,$0E,$93,$81,$47,$12,$93,$47,$11,$13,$A9
	.byte $FF,$47,$1A,$93,$BB,$47,$12,$93,$38,$47,$09,$8E,$47,$09,$94,$47
	.byte $05,$50,$47,$0B,$94,$D4,$47,$0A,$94,$C7,$20,$77,$91,$A2,$00,$86
	.byte $D7,$86,$D8,$86,$E1,$86,$E2,$8E,$08,$D0,$8E,$09,$D0,$8E,$0A,$D0
	.byte $8E,$0B,$D0,$8E,$0C,$D0,$8E,$0F,$80,$8E,$10,$80,$8E,$11,$80,$8E
	.byte $12,$80,$8E,$13,$80,$8E,$14,$80,$E8,$86,$05,$86,$D5,$86,$D6,$8E
	.byte $71,$6F,$A0,$06,$A2,$3B,$8C,$04,$6A,$8C,$1A,$80,$8E,$39,$6A,$8E
	.byte $1B,$80,$A9,$05,$8D,$16,$6F,$A9,$2A,$85,$DB,$85,$DE,$A9,$23,$8D
	.byte $24,$6F,$A9,$32,$8D,$25,$6F,$A9,$19,$A0,$02,$99,$95,$5C,$99,$E5
	.byte $5C,$88,$10,$F7,$A9,$12,$8D,$A0,$5C,$A9,$10,$8D,$A1,$5C,$8D,$A2
	.byte $5C,$8D,$A3,$5C,$A9,$09,$A0,$02,$99,$0C,$6F,$99,$0F,$6F,$47,$04
	.byte $1D,$02,$8D,$12,$6F,$A9,$00,$8D,$13,$6F,$8D,$14,$6F,$8D,$15,$6F
	.byte $A0,$0A,$A9,$00,$99,$00,$6F,$88,$10,$FA,$A9,$10,$A0,$06,$99,$85
	.byte $5C,$99,$D5,$47,$05,$44,$00,$A8,$99,$00,$7B,$99,$00,$7C,$99,$00
	.byte $7D,$99,$00,$7E,$99,$00,$7F,$88,$D0,$EE,$85,$04,$A0,$03,$B9,$76
	.byte $7A,$99,$C0,$02,$99,$12,$D0,$88,$10,$F4,$A0,$00,$A2,$5D,$84,$DC
	.byte $86,$DD,$B1,$DC,$29,$1F,$91,$DC,$88,$D0,$F7,$E6,$DD,$A5,$DD,$C9
	.byte $68,$D0,$EF,$47,$08,$19,$A9,$00,$A0,$C8,$91,$DC,$C8,$C0,$FF,$D0
	.byte $F9,$47,$07,$1B,$ED,$A2,$0A,$A9,$00,$8D,$1C,$80,$8D,$1D,$80,$A8
	.byte $99,$07,$6A,$99,$3C,$6A,$C8,$C8,$C8,$CA,$10,$F4,$A0,$23,$B9,$7A
	.byte $7A,$99,$3D,$6F,$99,$20,$80,$47,$06,$59,$6A,$8C,$30,$02,$8C,$02
	.byte $D4,$8E,$31,$02,$8E,$03,$D4,$A0,$D4,$A2,$87,$8C,$00,$02,$8E,$01
	.byte $02,$A9,$06,$A0,$D0,$A2,$88,$20,$5C,$E4,$AD,$44,$9C,$8D,$6F,$02
	.byte $8D,$1B,$D0,$A9,$03,$A2,$78,$8D,$1D,$D0,$8E,$07,$D4,$A9,$02,$20
	.byte $A0,$0F,$A5,$14,$69,$03,$C5,$14,$D0,$FC,$A0,$3E,$8C,$2F,$02,$8C
	.byte $00,$D4,$A2,$C0,$8E,$D3,$87,$A5,$14,$69,$02,$47,$04,$15,$47,$86
	.byte $B5,$4C,$46,$9C,$C0,$08,$85,$00,$84,$01,$A5,$DA,$F0,$0F,$C9,$03
	.byte $F0,$0B,$C9,$FF,$F0,$3D,$C9,$01,$F0,$78,$4C,$80,$88,$AD,$2C,$80
	.byte $8D,$0A,$D4,$47,$16,$03,$17,$D0,$AD,$2B,$80,$8D,$16,$D0,$AD,$2D
	.byte $80,$8D,$18,$D0,$A5,$DA,$C9,$03,$F0,$03,$4C,$C8,$88,$4C,$BE,$88
	.byte $A9,$00,$8D,$01,$D4,$AD,$04,$6A,$C9,$06,$F0,$07,$A9,$02,$8D,$01
	.byte $D4,$E6,$DA,$AD,$1E,$80,$8D,$04,$D4,$AD,$20,$80,$8D,$09,$D4,$A0
	.byte $07,$B9,$32,$80,$99,$00,$D0,$88,$10,$F7,$A0,$03,$B9,$23,$80,$99
	.byte $16,$47,$04,$0B,$86,$96,$20,$D9,$A6,$A6,$96,$4C,$C8,$88,$AD,$21
	.byte $47,$05,$26,$03,$B9,$27,$47,$07,$1B,$A0,$07,$B9,$3A,$47,$07,$31
	.byte $4C,$C8,$47,$07,$5E,$39,$6A,$C9,$3B,$F0,$05,$47,$05,$5E,$A9,$02
	.byte $AD,$1F,$47,$05,$5E,$22,$47,$07,$38,$2E,$47,$0A,$53,$7F,$24,$A6
	.byte $96,$47,$05,$2C,$D0,$47,$07,$9C,$86,$96,$20,$DE,$8B,$47,$05,$67
	.byte $E6,$DA,$A4,$01,$A5,$00,$28,$40,$AD,$D3,$87,$8D,$0E,$D4,$E6,$14
	.byte $AD,$10,$D0,$8D,$84,$02,$AD,$11,$D0,$8D,$85,$02,$A5,$E1,$C9,$01
	.byte $F0,$05,$AD,$6D,$6F,$F0,$4D,$A4,$DB,$B9,$CD,$79,$0A,$A8,$B9,$00
	.byte $78,$85,$DC,$B9,$01,$78,$85,$DD,$A0,$00,$AE,$24,$6F,$BD,$00,$7B
	.byte $29,$F0,$11,$DC,$9D,$00,$7B,$B1,$DC,$9D,$78,$7B,$E8,$C8,$C0,$0F
	.byte $D0,$EB,$AE,$24,$6F,$B1,$DC,$9D,$00,$7C,$9D,$78,$7C,$E8,$C8,$C0
	.byte $1E,$D0,$F2,$47,$07,$11,$7D,$9D,$78,$7D,$E8,$C8,$C0,$2D,$D0,$F2
	.byte $A5,$E2,$47,$05,$58,$6E,$6F,$F0,$53,$A4,$DE,$47,$12,$58,$25,$47
	.byte $05,$58,$0F,$85,$E0,$B1,$DC,$35,$04,$0A,$05,$E0,$9D,$00,$7B,$47
	.byte $08,$5D,$E5,$AE,$25,$47,$05,$4C,$7E,$9D,$78,$7E,$47,$07,$5D,$47
	.byte $06,$11,$7F,$9D,$78,$7F,$47,$06,$5D,$20,$A9,$89,$20,$9A,$8A,$20
	.byte $49,$92,$68,$A8,$68,$AA,$68,$40,$A2,$02,$BD,$3D,$6F,$9D,$20,$80
	.byte $CA,$10,$F7,$86,$DA,$A2,$0E,$BD,$40,$6F,$25,$97,$05,$9D,$9D,$23
	.byte $80,$CA,$10,$F3,$A2,$0F,$BD,$4F,$6F,$9D,$32,$47,$04,$1C,$AD,$5F
	.byte $6F,$25,$8D,$8D,$1E,$80,$AD,$60,$47,$04,$08,$1F,$80,$AD,$1C,$80
	.byte $8D,$07,$6A,$8D,$0A,$6A,$8D,$0D,$6A,$8D,$10,$6A,$8D,$13,$6A,$8D
	.byte $16,$6A,$8D,$19,$6A,$8D,$1C,$6A,$8D,$1F,$6A,$8D,$22,$6A,$8D,$25
	.byte $6A,$AD,$1D,$80,$8D,$3C,$6A,$8D,$3F,$6A,$8D,$42,$6A,$8D,$45,$6A
	.byte $8D,$48,$6A,$8D,$4B,$6A,$8D,$4E,$6A,$8D,$51,$6A,$8D,$54,$6A,$8D
	.byte $57,$6A,$8D,$5A,$6A,$AD,$1A,$80,$8D,$04,$6A,$AD,$1B,$80,$8D,$39
	.byte $6A,$A5,$97,$10,$18,$AD,$42,$6F,$25,$8E,$8D,$25,$80,$AD,$4D,$47
	.byte $04,$08,$30,$80,$AD,$4A,$47,$04,$08,$2D,$80,$47,$86,$28,$06,$AD
	.byte $42,$6F,$47,$04,$1D,$47,$45,$D7,$06,$AD,$4D,$6F,$8D,$30,$80,$A5
	.byte $92,$F0,$0D,$AD,$0A,$D2,$29,$70,$09,$80,$8D,$00,$6A,$4C,$99,$8A
	.byte $A5,$8C,$10,$1A,$A6,$91,$BD,$00,$9B,$47,$05,$11,$A5,$91,$29,$80
	.byte $85,$12,$A5,$91,$29,$7F,$69,$01,$09,$12,$85,$91,$60,$C6,$F0,$10
	.byte $06,$A9,$06,$85,$F0,$E6,$EF,$A5,$05,$F0,$0E,$C6,$05,$D0,$0A,$A9
	.byte $00,$A0,$0B,$99,$B4,$5C,$88,$10,$FA,$AD,$01,$6F,$F0,$02,$E6,$04
	.byte $A0,$0A,$B9,$00,$6F,$C9,$07,$D0,$02,$E6,$04,$88,$10,$F4,$A5,$14
	.byte $29,$07,$C9,$07,$D0,$20,$A5,$04,$F0,$1C,$A2,$03,$DE,$12,$6F,$10
	.byte $15,$A9,$09,$9D,$12,$6F,$CA,$10,$F3,$A9,$00,$8D,$71,$6F,$A2,$03
	.byte $47,$05,$0D,$FA,$A2,$03,$BD,$12,$6F,$09,$10,$9D,$A0,$5C,$CA,$10
	.byte $F5,$A9,$00,$85,$04,$47,$07,$39,$52,$AD,$00,$80,$F0,$24,$A2,$02
	.byte $DE,$7F,$59,$BD,$7F,$59,$C9,$0F,$D0,$18,$A9,$19,$9D,$7F,$59,$CA
	.byte $10,$EE,$A9,$00,$8D,$00,$80,$A9,$10,$8D,$7F,$59,$8D,$80,$59,$8D
	.byte $81,$59,$AD,$01,$47,$06,$29,$37,$5B,$BD,$37,$5B,$47,$07,$29,$37
	.byte $5B,$47,$06,$29,$01,$47,$04,$29,$37,$5B,$8D,$38,$5B,$8D,$39,$5B
	.byte $47,$84,$73,$1F,$A5,$D1,$F0,$1B,$A2,$02,$DE,$0C,$6F,$10,$14,$A9
	.byte $09,$9D,$0C,$47,$06,$90,$85,$D5,$A2,$02,$47,$05,$0C,$FA,$A2,$02
	.byte $BD,$0C,$47,$04,$8F,$95,$47,$04,$8F,$47,$84,$4C,$1F,$A5,$D2,$47
	.byte $05,$31,$0F,$47,$06,$31,$0F,$47,$07,$31,$D6,$A2,$02,$47,$05,$0C
	.byte $47,$04,$31,$0F,$47,$04,$31,$E5,$47,$04,$31,$A5,$14,$D0,$19,$A2
	.byte $0B,$BD,$18,$6F,$30,$0F,$F0,$0D,$BD,$18,$6F,$18,$69,$0F,$10,$02
	.byte $29,$80,$9D,$18,$6F,$CA,$10,$E9,$60,$AD,$04,$D0,$0D,$05,$D0,$0D
	.byte $00,$D0,$0D,$01,$D0,$85,$D1,$AD,$06,$D0,$0D,$07,$D0,$0D,$02,$D0
	.byte $0D,$03,$D0,$85,$D2,$8D,$1E,$D0,$A5,$D5,$F0,$04,$A5,$E1,$F0,$03
	.byte $4C,$DE,$8D,$A5,$D7,$F0,$2A,$A5,$14,$29,$01,$F0,$24,$A5,$DB,$C5
	.byte $D9,$B0,$0E,$C6,$DB,$A5,$DB,$C9,$2A,$F0,$12,$C9,$26,$F0,$0E,$D0
	.byte $10,$E6,$47,$06,$0E,$04,$C9,$2E,$D0,$04,$A9,$00,$85,$D7,$A5,$FF
	.byte $D0,$03,$F0,$01,$60,$AD,$00,$D3,$05,$98,$25,$99,$29,$02,$D0,$49
	.byte $AD,$84,$02,$D0,$44,$AD,$24,$6F,$C9,$52,$B0,$3D,$C9,$45,$90,$39
	.byte $47,$04,$30,$D0,$33,$AD,$1C,$80,$18,$69,$17,$A8,$B9,$00,$69,$F0
	.byte $27,$29,$7F,$8D,$73,$6F,$A5,$D1,$F0,$1E,$E6,$E1,$CE,$24,$6F,$A9
	.byte $00,$85,$D1,$8D,$4F,$6F,$8D,$50,$6F,$8D,$53,$6F,$8D,$54,$6F,$8D
	.byte $00,$80,$8D,$6D,$6F,$4C,$5B,$47,$04,$89,$03,$4C,$34,$8D,$47,$07
	.byte $5B,$AA,$29,$0C,$C9,$0C,$D0,$1F,$47,$05,$7E,$19,$47,$04,$06,$90
	.byte $0B,$A5,$DB,$C9,$2E,$F0,$0D,$C6,$DB,$4C,$C5,$8C,$A5,$DB,$C9,$26
	.byte $F0,$02,$E6,$DB,$8A,$29,$04,$D0,$33,$A5,$DB,$F0,$2F,$C9,$2B,$B0
	.byte $10,$47,$05,$BA,$29,$D0,$5A,$A9,$53,$85,$D9,$85,$D7,$10,$52,$C6
	.byte $DB,$47,$05,$12,$2D,$F0,$0D,$C9,$2C,$D0,$44,$47,$04,$16,$AD,$40
	.byte $9C,$85,$DB,$85,$D7,$10,$37,$8A,$29,$08,$D0,$32,$A5,$DB,$C9,$53
	.byte $F0,$2C,$C9,$2A,$90,$47,$06,$E6,$2B,$D0,$20,$A9,$01,$47,$05,$3A
	.byte $18,$E6,$DB,$47,$05,$12,$27,$F0,$0C,$C9,$28,$47,$84,$7E,$85,$D9
	.byte $A9,$27,$47,$04,$39,$47,$09,$9C,$01,$D0,$0C,$47,$04,$F3,$19,$F0
	.byte $14,$CE,$24,$6F,$D0,$0F,$8A,$29,$02,$D0,$0A,$47,$04,$11,$5E,$F0
	.byte $03,$EE,$24,$6F,$A5,$E1,$D0,$26,$A4,$DB,$B9,$CD,$79,$0A,$0A,$A8
	.byte $A9,$78,$18,$79,$A9,$79,$8D,$53,$6F,$C8,$47,$04,$07,$54,$47,$06
	.byte $07,$4F,$47,$06,$07,$50,$6F,$A4,$DB,$B9,$21,$7A,$F0,$52,$AA,$47
	.byte $05,$E1,$24,$AD,$1C,$80,$C9,$D4,$D0,$05,$A9,$00,$8D,$1C,$80,$CE
	.byte $5F,$6F,$10,$0E,$A9,$03,$8D,$5F,$6F,$47,$45,$4B,$01,$8D,$1C,$80
	.byte $CA,$D0,$DE,$F0,$27,$47,$04,$24,$00,$D0,$05,$A9,$D4,$8D,$1C,$80
	.byte $EE,$5F,$6F,$AD,$5F,$6F,$C9,$04,$D0,$0E,$A9,$00,$47,$06,$29,$38
	.byte $E9,$47,$06,$29,$D9,$A5,$D6,$F0,$04,$A5,$E2,$F0,$03,$4C,$BF,$8F
	.byte $A5,$D8,$47,$49,$E1,$DE,$C5,$DF,$B0,$0E,$C6,$DE,$A5,$DE,$47,$4B
	.byte $E1,$47,$06,$0E,$47,$48,$E1,$D8,$47,$4A,$E1,$29,$20,$D0,$49,$AD
	.byte $85,$47,$44,$DD,$25,$47,$4A,$DD,$DE,$47,$45,$DD,$1D,$47,$4D,$DD
	.byte $74,$6F,$A5,$D2,$F0,$1E,$E6,$E2,$CE,$25,$47,$44,$DD,$D2,$8D,$59
	.byte $6F,$8D,$5A,$6F,$8D,$5D,$6F,$8D,$5E,$6F,$8D,$01,$80,$8D,$6E,$6F
	.byte $4C,$3C,$47,$04,$85,$03,$4C,$11,$8F,$AD,$00,$D3,$35,$04,$4A,$05
	.byte $9A,$25,$9B,$47,$46,$E0,$1B,$47,$05,$7D,$15,$90,$0B,$A5,$DE,$47
	.byte $45,$DC,$DE,$4C,$A2,$8E,$A5,$DE,$47,$45,$DC,$DE,$47,$46,$DC,$DE
	.byte $47,$47,$DC,$47,$04,$A7,$47,$46,$DC,$DF,$85,$D8,$10,$52,$C6,$DE
	.byte $47,$05,$12,$47,$4A,$DC,$DF,$47,$44,$DC,$DE,$85,$D8,$47,$48,$DC
	.byte $DE,$47,$49,$DC,$47,$04,$28,$47,$46,$DC,$47,$04,$3A,$18,$E6,$DE
	.byte $47,$05,$12,$47,$4A,$DC,$DF,$A9,$27,$47,$04,$39,$47,$0C,$9B,$47
	.byte $44,$DF,$25,$47,$46,$DF,$25,$47,$49,$DF,$25,$47,$46,$DF,$25,$6F
	.byte $A5,$E2,$D0,$26,$A4,$DE,$47,$4D,$DF,$5D,$47,$46,$D1,$5E,$47,$06
	.byte $07,$59,$47,$06,$07,$5A,$6F,$A4,$DE,$47,$47,$DF,$DE,$47,$45,$DF
	.byte $1D,$47,$48,$DF,$1D,$80,$CE,$60,$47,$46,$DF,$60,$6F,$47,$45,$4D
	.byte $01,$8D,$1D,$47,$47,$DF,$1D,$47,$48,$DF,$1D,$80,$EE,$60,$6F,$AD
	.byte $60,$47,$48,$DF,$47,$05,$29,$47,$44,$DF,$47,$04,$29,$D9,$AD,$1C
	.byte $80,$85,$1D,$AD,$1D,$80,$85,$1F,$A5,$1D,$C9,$19,$B0,$06,$A5,$1F
	.byte $C9,$BA,$B0,$0C,$A5,$1F,$C9,$19,$B0,$4C,$A5,$1D,$C9,$BA,$90,$46
	.byte $47,$05,$06,$1D,$A5,$1D,$18,$69,$5E,$85,$1D,$A5,$1F,$85,$1B,$18
	.byte $69,$32,$85,$1F,$A5,$1B,$C9,$BA,$90,$2A,$A5,$1F,$18,$69,$2C,$85
	.byte $1F,$47,$04,$35,$90,$1D,$47,$04,$0D,$5E,$47,$04,$48,$47,$06,$23
	.byte $1D,$47,$05,$23,$07,$47,$04,$39,$2C,$47,$04,$39,$C5,$1D,$B0,$0C
	.byte $A5,$1D,$38,$E5,$47,$04,$5B,$33,$4C,$42,$90,$A5,$1F,$38,$E5,$47
	.byte $04,$73,$27,$06,$1D,$06,$1D,$06,$1F,$06,$1F,$A5,$1D,$38,$ED,$5F
	.byte $6F,$47,$04,$2B,$38,$ED,$60,$6F,$47,$04,$49,$38,$E5,$1F,$85,$1A
	.byte $18,$69,$78,$85,$1D,$4C,$72,$90,$20,$12,$91,$20,$21,$91,$4C,$D5
	.byte $90,$47,$C8,$11,$A5,$1D,$47,$45,$32,$5B,$47,$46,$24,$5C,$47,$06
	.byte $07,$57,$47,$06,$07,$58,$6F,$A9,$78,$38,$E5,$1A,$85,$1D,$47,$48
	.byte $5F,$47,$07,$2D,$55,$47,$06,$1F,$56,$47,$06,$07,$51,$47,$06,$07
	.byte $52,$6F,$AD,$6D,$6F,$D0,$03,$20,$12,$91,$AD,$6E,$47,$04,$08,$21
	.byte $91,$A5,$D5,$D0,$1A,$A9,$00,$8D,$4F,$6F,$8D,$50,$6F,$8D,$53,$6F
	.byte $8D,$54,$6F,$8D,$57,$6F,$8D,$58,$6F,$8D,$5B,$6F,$8D,$5C,$6F,$A5
	.byte $D6,$47,$05,$1E,$51,$6F,$47,$84,$A1,$52,$47,$85,$A4,$55,$47,$85
	.byte $A7,$56,$47,$84,$AA,$60,$47,$06,$1B,$52,$47,$05,$15,$56,$47,$05
	.byte $0F,$47,$0B,$3C,$60,$A5,$ED,$C9,$2C,$90,$01,$60,$A4,$F8,$B9,$00
	.byte $83,$4A,$4A,$4A,$18,$69,$4E,$8D,$5E,$91,$8D,$61,$91,$69,$01,$8D
	.byte $64,$91,$8D,$67,$47,$04,$08,$6A,$91,$8D,$6D,$91,$A2,$02,$A4,$ED
	.byte $B9,$00,$4E,$99,$D4,$4E,$B9,$00,$4F,$99,$D4,$4F,$B9,$00,$50,$99
	.byte $D4,$50,$C8,$C0,$2C,$F0,$03,$CA,$10,$E6,$47,$0C,$40,$85,$F3,$69
	.byte $01,$85,$F5,$69,$01,$85,$F7,$A5,$ED,$85,$F2,$85,$F4,$85,$F6,$A9
	.byte $60,$85,$41,$A2,$00,$A0,$00,$B1,$F2,$9D,$B6,$7A,$29,$80,$05,$41
	.byte $91,$F2,$E6,$41,$E8,$B1,$F4,$47,$08,$0E,$F4,$47,$04,$0E,$F6,$47
	.byte $08,$0E,$F6,$E6,$41,$E8,$C8,$C0,$D4,$D0,$02,$A0,$00,$E0,$09,$D0
	.byte $CB,$47,$1E,$5B,$47,$04,$57,$BD,$B6,$7A,$91,$F2,$E8,$47,$04,$06
	.byte $F4,$47,$05,$06,$F6,$47,$0B,$3F,$E3,$60,$A2,$00,$86,$B4,$A0,$77
	.byte $84,$B5,$A9,$00,$85,$B7,$BD,$B6,$7A,$85,$B6,$06,$B6,$06,$B6,$26
	.byte $B7,$47,$04,$04,$A5,$B7,$18,$69,$74,$85,$B7,$A0,$07,$B1,$B6,$91
	.byte $B4,$88,$10,$F9,$A5,$B4,$18,$69,$08,$85,$B4,$E8,$E0,$09,$D0,$D1
	.byte $60,$20,$D2,$91,$20,$30,$91,$A5,$F8,$18,$69,$01,$29,$3F,$85,$F8
	.byte $A8,$B9,$40,$83,$F0,$13,$C6,$EE,$10,$0F,$A9,$03,$85,$EE,$A6,$ED
	.byte $CA,$E0,$FF,$D0,$02,$A2,$D3,$86,$ED,$20,$77,$91,$20,$11,$92,$A6
	.byte $F8,$BD,$00,$83,$29,$07,$AA,$A5,$EE,$0A,$A8,$B9,$E6,$92,$18,$69
	.byte $B4,$85,$AB,$B9,$E7,$92,$85,$AA,$A5,$EF,$29,$07,$0A,$A8,$B9,$EF
	.byte $92,$18,$65,$AA,$85,$AA,$A5,$AB,$69,$00,$85,$AB,$B9,$EE,$92,$18
	.byte $65,$AB,$85,$AB,$A9,$0F,$85,$FC,$A5,$AA,$85,$FD,$A5,$AB,$18,$69
	.byte $06,$85,$FE,$A0,$00,$BD,$00,$77,$31,$FD,$11,$AA,$9D,$00,$77,$C8
	.byte $BD,$18,$47,$06,$0B,$18,$77,$C8,$BD,$30,$47,$06,$0B,$30,$77,$C8
	.byte $E8,$C6,$FC,$10,$DA,$4C,$30,$91,$00,$00,$01,$80,$03,$00,$04,$80
	.byte $00,$00,$00,$30,$00,$60,$00,$90,$00,$C0,$00,$F0,$01,$20,$01,$50
	.byte $47,$61,$2C,$47,$45,$83,$47,$46,$7B,$47,$46,$73,$47,$4D,$2C,$00
	.byte $A9,$00,$85,$00,$A9,$01,$8D,$3F,$9C,$8D,$3E,$9C,$A2,$80,$A9,$00
	.byte $9D,$84,$02,$A9,$04,$9D,$85,$02,$A9,$53,$85,$0A,$A9,$E4,$85,$0B
	.byte $A5,$00,$0A,$A8,$B9,$80,$93,$A2,$C8,$9D,$42,$02,$B9,$81,$93,$9D
	.byte $43,$02,$20,$7D,$93,$18,$E6,$00,$A5,$00,$C9,$50,$D0,$E2,$60,$6C
	.byte $0A,$00,$01,$00,$13,$00,$25,$00,$37,$00,$49,$00,$5B,$00,$6D,$00
	.byte $7F,$00,$91,$00,$A3,$00,$B5,$00,$C7,$00,$D9,$00,$EB,$00,$FD,$00
	.byte $0F,$01,$21,$01,$33,$01,$45,$01,$57,$01,$69,$01,$7B,$01,$8D,$01
	.byte $9F,$01,$B1,$01,$C3,$01,$D5,$01,$E7,$01,$F9,$01,$0B,$02,$1D,$02
	.byte $2F,$02,$41,$02,$53,$02,$65,$02,$77,$02,$89,$02,$9B,$02,$AD,$02
	.byte $BF,$02,$BF,$02,$AD,$02,$9B,$02,$89,$02,$77,$02,$65,$02,$53,$02
	.byte $41,$02,$2F,$02,$1D,$02,$0B,$02,$F9,$01,$E7,$01,$D5,$01,$C3,$01
	.byte $B1,$01,$9F,$01,$8D,$01,$7B,$01,$69,$01,$57,$01,$45,$01,$33,$01
	.byte $21,$01,$0F,$01,$FD,$00,$EB,$00,$D9,$00,$C7,$00,$B5,$00,$A3,$00
	.byte $91,$00,$7F,$00,$6D,$00,$5B,$00,$49,$00,$37,$00,$25,$00,$13,$00
	.byte $01,$35,$FF,$00,$47,$10,$03,$F7,$00,$35,$10,$70,$35,$10,$47,$10
	.byte $06,$00,$10,$20,$30,$40,$50,$60,$70,$70,$60,$50,$40,$30,$20,$10
	.byte $00,$47,$3F,$10,$47,$30,$10,$35,$41,$00,$2D,$21,$38,$2C,$21,$34
	.byte $EE,$16,$6F,$A0,$87,$A2,$9D,$A9,$01,$84,$0C,$86,$0D,$85,$09,$20
	.byte $6A,$9E,$A5,$14,$E9,$01,$C5,$14,$D0,$FC,$4C,$85,$9C,$AC,$16,$6F
	.byte $A2,$03,$AD,$0A,$D2,$29,$7F,$D0,$06,$CA,$F0,$13,$88,$D0,$F3,$88
	.byte $D0,$EE,$EE,$D0,$A2,$D0,$05,$EE,$D1,$A2,$F0,$03,$4C,$3B,$9D,$AC
	.byte $0A,$D2,$88,$D0,$FD,$47,$04,$23,$0F,$C9,$0B,$B0,$F1,$8D,$04,$80
	.byte $CD,$73,$6F,$D0,$47,$04,$1A,$CD,$74,$6F,$F0,$F8,$AA,$BD,$00,$6F
	.byte $C9,$07,$47,$05,$10,$FE,$00,$6F,$BD,$18,$6F,$30,$03,$FE,$18,$6F
	.byte $A0,$00,$AD,$04,$80,$18,$69,$5D,$84,$E6,$85,$E7,$8A,$35,$04,$0A
	.byte $A8,$A2,$00,$B9,$00,$68,$9D,$B4,$5C,$C8,$E8,$E0,$0B,$D0,$F4,$A9
	.byte $FF,$85,$05,$A0,$CF,$B1,$E6,$F0,$07,$88,$C0,$C8,$D0,$F7,$F0,$50
	.byte $47,$04,$5F,$1F,$F0,$F9,$C9,$1C,$B0,$F5,$91,$E6,$8D,$0D,$80,$98
	.byte $38,$E9,$C8,$AA,$47,$05,$7A,$FA,$AD,$0A,$D2,$C9,$C8,$B0,$F9,$A8
	.byte $B1,$E6,$F0,$F4,$C9,$1C,$B0,$F0,$CD,$0D,$80,$F0,$EB,$8C,$05,$80
	.byte $8A,$35,$05,$0A,$AC,$05,$80,$11,$E6,$91,$E6,$AD,$16,$6F,$C9,$1F
	.byte $F0,$09,$A5,$14,$29,$02,$F0,$03,$EE,$16,$6F,$AD,$71,$47,$04,$A1
	.byte $1D,$9F,$A5,$D5,$05,$D6,$D0,$6A,$20,$5B,$9E,$47,$09,$03,$A9,$00
	.byte $8D,$00,$D4,$A9,$02,$8D,$F3,$02,$A9,$00,$8D,$5F,$10,$8D,$60,$10
	.byte $20,$A0,$0F,$20,$5B,$9E,$AD,$84,$02,$F0,$FB,$AD,$85,$02,$F0,$F6
	.byte $AD,$1F,$D0,$C9,$07,$D0,$EF,$A9,$06,$A0,$5F,$A2,$E4,$20,$5C,$E4
	.byte $47,$08,$28,$A9,$02,$85,$09,$20,$80,$04,$A9,$00,$8D,$2F,$02,$8D
	.byte $00,$D4,$47,$07,$37,$47,$05,$2D,$F9,$A9,$00,$8D,$0E,$D4,$6C,$02
	.byte $00,$AD,$1B,$6F,$F0,$42,$C9,$80,$F0,$2B,$AD,$21,$6F,$F0,$64,$C9
	.byte $80,$F0,$40,$AD,$1E,$6F,$C9,$00,$D0,$03,$4C,$50,$9E,$C9,$80,$F0
	.byte $5D,$AD,$1C,$47,$06,$0E,$64,$9E,$C9,$80,$D0,$03,$4C,$9B,$9E,$4C
	.byte $63,$9C,$47,$04,$FA,$01,$A8,$A9,$01,$99,$5F,$10,$A9,$FF,$8D,$1B
	.byte $6F,$4C,$BC,$9D,$47,$08,$73,$47,$04,$0B,$FF,$8D,$21,$6F,$47,$05
	.byte $23,$D0,$0A,$47,$45,$83,$85,$98,$4C,$C5,$9D,$AD,$0A,$D2,$09,$02
	.byte $85,$99,$4C,$C5,$9D,$A9,$FF,$85,$99,$A9,$00,$47,$05,$15,$A9,$FF
	.byte $8D,$1E,$47,$0E,$2B,$9A,$4C,$D3,$47,$07,$2B,$9B,$4C,$D3,$47,$04
	.byte $2B,$9B,$A9,$00,$47,$05,$15,$A5,$14,$69,$14,$47,$84,$00,$60,$20
	.byte $6A,$9E,$4C,$E4,$47,$04,$1A,$8D,$85,$8E,$85,$97,$A9,$00,$85,$9D
	.byte $85,$92,$85,$8C,$A9,$02,$85,$8F,$A2,$00,$A0,$0A,$BD,$06,$6A,$29
	.byte $F0,$09,$04,$9D,$06,$6A,$9D,$3B,$6A,$E8,$E8,$E8,$88,$10,$ED,$A9
	.byte $80,$8D,$00,$6A,$60,$A9,$FF,$8D,$1C,$47,$05,$6B,$07,$F0,$18,$C9
	.byte $01,$F0,$2E,$C9,$02,$F0,$31,$C9,$03,$F0,$52,$C9,$04,$F0,$55,$C9
	.byte $05,$F0,$5C,$C9,$06,$F0,$5B,$A9,$80,$85,$8C,$47,$04,$23,$80,$85
	.byte $91,$AD,$0A,$D2,$0D,$0A,$D2,$10,$04,$A9,$01,$85,$92,$47,$04,$6F
	.byte $00,$85,$8D,$4C,$E4,$9D,$47,$0A,$62,$02,$9D,$06,$6A,$BD,$3B,$47
	.byte $06,$0A,$47,$07,$69,$E6,$A9,$00,$85,$8E,$47,$04,$2C,$0F,$85,$97
	.byte $47,$06,$33,$97,$A9,$08,$85,$9D,$4C,$E4,$9D,$4C,$D9,$9E,$4C,$E0
	.byte $9E,$A9,$00,$A2,$07,$9D,$00,$D0,$CA,$10,$FA,$47,$49,$C6,$47,$4A
	.byte $B2,$07,$A0,$62,$47,$06,$09,$40,$8D,$0E,$D4,$A0,$00,$A2,$04,$8C
	.byte $C6,$02,$8C,$C8,$02,$8E,$C5,$02,$A9,$23,$8D,$2F,$02,$A0,$00,$A2
	.byte $A0,$8C,$30,$02,$8C,$02,$D4,$8E,$31,$02,$8E,$03,$D4,$A9,$03,$8D
	.byte $0F,$D2,$47,$84,$19,$D2,$A9,$0F,$8D,$01,$D2,$AC,$0A,$D2,$AD,$0A
	.byte $D2,$99,$00,$A4,$47,$04,$BE,$3F,$85,$00,$0A,$65,$00,$A8,$47,$87
	.byte $84,$99,$01,$A0,$99,$C1,$A0,$99,$81,$A1,$99,$41,$A2,$4C,$78,$9F
	.byte $35,$5E,$00

; End of cartridge image.


; ---- segment 28: $0500-$0507 (8 bytes) ----
; STAGE 7 depacker config — decoded:
;   $20/$21 = $8000   input start  (= where seg 27 was loaded)
;   $22/$23 = $A000   output end   → output ends in $8000..$9FFF
;                     (where the program's main entry $8464 lives!)
;   $24/$25 = $91B3   input end
;   $26     = $60     pass-selector B + C  (no A this time)
;   $27     = $8B     expected sum
	org $0500

s28_L_0500
	brk
	.byte $80,$00,$A0,$B3,$91,$60,$8B

; End of cartridge image.


; ---- segment 29: $02E2-$02E3 (2 bytes) ----
	org $02E2
	.word $0519 ; INITAD

; ---- segment 30: $A000-$AE3E (3647 bytes) ----
; STAGE-8 (final) COMPRESSED PAYLOAD.  3647 bytes, B + C passes.
; Decompresses into $A000..$BBFF (~7 KB).  This is the LAST stage;
; output ends at $BC00 — exactly where segment 35 will paste its
; relocatable tables a moment later.
	org $A000

s30_L_A000
	.byte $23,$22,$4F,$4D,$A4,$4F,$44,$A4,$4F,$33,$A4,$4F,$49,$A4,$4F,$69
	.byte $A4,$4F,$A4,$A4,$4F,$1C,$A4,$4F,$37,$A4,$4F,$9D,$A4,$4F,$4E,$A4
	.byte $4F,$91,$A4,$4F,$10,$A4,$4F,$68,$A4,$4F,$3A,$A4,$4F,$4F,$A4,$4F
	.byte $2C,$A4,$4F,$7D,$A4,$4F,$5F,$A4,$4F,$3B,$A4,$4F,$30,$A4,$4F,$54
	.byte $A4,$4F,$41,$A4,$4F,$8D,$A4,$4F,$9B,$A4,$4F,$59,$A4,$4F,$9C,$A4
	.byte $4F,$6E,$23,$05,$18,$91,$A4,$4F,$63,$23,$05,$2D,$1F,$A4,$4F,$17
	.byte $A4,$4F,$85,$A4,$4F,$8F,$A4,$4F,$4C,$A4,$23,$04,$6C,$38,$23,$05
	.byte $69,$51,$A4,$4F,$04,$23,$05,$1E,$9E,$A4,$4F,$A5,$A4,$4F,$42,$A4
	.byte $4F,$2A,$A4,$4F,$2E,$A4,$4F,$0C,$23,$05,$42,$85,$A4,$4F,$2D,$23
	.byte $05,$66,$56,$A4,$4F,$90,$A4,$4F,$03,$A4,$4F,$BB,$A4,$4F,$7B,$23
	.byte $05,$42,$58,$23,$05,$24,$5A,$23,$05,$A5,$67,$A4,$4F,$BD,$23,$05
	.byte $54,$23,$3F,$C0,$23,$3F,$C0,$23,$3F,$C0,$23,$7F,$80,$23,$7F,$80
	.byte $23,$7F,$80,$23,$7F,$80,$23,$BF,$40,$23,$11,$C0,$41,$0C,$A0,$25
	.byte $F7,$00,$00,$85,$00,$00,$2D,$00,$00,$5F,$00,$00,$56,$00,$00,$90
	.byte $00,$00,$03,$00,$00,$BB,$00,$00,$7B,$00,$00,$4C,$00,$00,$58,$00
	.byte $00,$0C,$00,$00,$5A,$00,$00,$1C,$00,$00,$67,$00,$00,$BD,$22,$FF
	.byte $00,$00,$00,$05,$28,$20,$B4,$90,$60,$38,$A0,$F0,$60,$20,$B0,$5C
	.byte $E0,$44,$90,$C8,$10,$C1,$F9,$C8,$A5,$11,$98,$91,$C0,$51,$71,$6D
	.byte $B2,$D8,$31,$82,$51,$33,$11,$B3,$A2,$32,$81,$A9,$72,$91,$D6,$D2
	.byte $B9,$6D,$81,$21,$93,$73,$93,$95,$83,$53,$83,$13,$37,$E3,$64,$68
	.byte $D3,$AA,$EF,$FA,$24,$C4,$AD,$24,$F4,$B4,$BA,$64,$42,$E5,$74,$4A
	.byte $14,$2A,$6A,$55,$85,$35,$B3,$01,$BE,$7B,$55,$A9,$10,$45,$05,$E5
	.byte $D5,$C6,$94,$D0,$54,$76,$86,$DF,$E6,$AD,$96,$86,$B1,$A6,$8B,$96
	.byte $96,$46,$96,$97,$E7,$67,$E7,$07,$F7,$37,$97,$57,$59,$E7,$8B,$D7
	.byte $3B,$47,$E7,$A8,$B8,$D1,$D8,$F5,$6C,$A8,$C8,$49,$9B,$F7,$88,$81
	.byte $38,$F4,$C3,$84,$59,$5C,$29,$6F,$09,$9C,$A9,$59,$49,$39,$0C,$39
	.byte $44,$B9,$E1,$BA,$1A,$BE,$16,$A5,$BD,$06,$BA,$2A,$8D,$6A,$AA,$DA
	.byte $5D,$2D,$FD,$24,$E6,$31,$5B,$35,$1B,$25,$78,$3A,$BB,$DD,$D5,$DB
	.byte $BB,$2B,$40,$1C,$4C,$4C,$EC,$C3,$0C,$6C,$CC,$BC,$9D,$1E,$6C,$FC
	.byte $3C,$BC,$E3,$8D,$5D,$49,$66,$46,$26,$1D,$DD,$BD,$BB,$AD,$3B,$55
	.byte $42,$BD,$FD,$C3,$17,$4E,$0E,$20,$43,$EB,$7D,$DD,$EE,$DE,$89,$BE
	.byte $41,$83,$BE,$9E,$2F,$6F,$EC,$E7,$7F,$E0,$FF,$1F,$3F,$EF,$27,$1F
	.byte $96,$03,$0F,$22,$FF,$00,$22,$DA,$00,$A5,$14,$29,$01,$D0,$07,$A5
	.byte $E2,$F0,$0A,$4C,$76,$AD,$A5,$E1,$F0,$03,$4C,$EE,$A6,$60,$A5,$E1
	.byte $C9,$01,$F0,$70,$C9,$FF,$D0,$03,$4C,$00,$A8,$C9,$14,$D0,$03,$4C
	.byte $44,$A8,$C9,$0A,$D0,$03,$4C,$A0,$A8,$C9,$1E,$D0,$03,$4C,$AA,$A8
	.byte $C9,$FE,$D0,$03,$4C,$DC,$A8,$C9,$02,$D0,$03,$4C,$99,$A7,$C9,$28
	.byte $D0,$03,$4C,$D0,$A8,$C9,$33,$D0,$03,$4C,$E7,$AB,$C9,$34,$D0,$03
	.byte $4C,$20,$AD,$C9,$35,$D0,$03,$4C,$5B,$AD,$C9,$36,$D0,$03,$4C,$68
	.byte $AD,$C9,$37,$D0,$03,$4C,$6E,$AD,$C9,$83,$23,$06,$23,$84,$D0,$03
	.byte $4C,$80,$AA,$C9,$97,$23,$06,$0E,$98,$23,$04,$07,$A9,$AC,$73,$6F
	.byte $B9,$00,$6F,$D0,$1E,$A9,$88,$8D,$87,$6A,$A9,$70,$8D,$3D,$6F,$A9
	.byte $82,$8D,$1A,$80,$20,$F5,$A7,$A9,$FF,$8D,$73,$6F,$85,$E1,$85,$E3
	.byte $4C,$00,$A8,$CC,$74,$6F,$D0,$04,$A9,$60,$D0,$DB,$20,$20,$AB,$E6
	.byte $E1,$60,$20,$6E,$AB,$AD,$73,$6F,$22,$04,$0A,$A8,$A2,$00,$B9,$00
	.byte $68,$C9,$40,$90,$02,$09,$20,$29,$3F,$9D,$F0,$59,$C8,$E8,$E0,$0B
	.byte $D0,$EC,$A9,$10,$8D,$98,$5A,$A9,$00,$8D,$46,$5A,$A2,$0F,$AC,$24
	.byte $6F,$99,$00,$7C,$C8,$CA,$10,$F9,$A9,$19,$8D,$7F,$59,$8D,$80,$59
	.byte $8D,$81,$59,$A9,$F4,$8D,$06,$80,$A9,$0A,$85,$E1,$23,$06,$72,$62
	.byte $8D,$1A,$80,$A9,$FF,$85,$E3,$4C,$F5,$A7,$A0,$08,$A2,$00,$8C,$41
	.byte $6F,$8E,$42,$6F,$60,$A5,$E3,$C9,$FF,$D0,$08,$AD,$84,$02,$F0,$38
	.byte $E6,$E3,$60,$AD,$84,$02,$D0,$30,$A9,$00,$85,$E1,$A9,$06,$8D,$1A
	.byte $80,$8D,$6D,$6F,$A9,$74,$8D,$3D,$6F,$AD,$7E,$7A,$8D,$41,$6F,$AD
	.byte $7F,$7A,$8D,$42,$6F,$23,$05,$B1,$A2,$18,$A9,$00,$AC,$09,$80,$23
	.byte $07,$73,$60,$EE,$06,$80,$AD,$06,$80,$D0,$09,$A9,$1E,$85,$E1,$A9
	.byte $E7,$23,$04,$75,$00,$85,$CB,$AD,$73,$6F,$18,$69,$5D,$85,$CC,$A9
	.byte $0B,$85,$CD,$A9,$59,$85,$CE,$A2,$0A,$A0,$11,$B1,$CB,$C9,$20,$90
	.byte $14,$AD,$06,$80,$29,$10,$0A,$0A,$0A,$8D,$08,$80,$B1,$CD,$29,$7F
	.byte $4D,$08,$80,$91,$CD,$88,$10,$E3,$A5,$CB,$18,$69,$12,$85,$CB,$A5
	.byte $CD,$18,$69,$28,$85,$CD,$90,$02,$E6,$CE,$CA,$10,$CC,$23,$04,$5C
	.byte $D0,$04,$A9,$14,$85,$E1,$23,$05,$0A,$FA,$A9,$28,$85,$E1,$A9,$01
	.byte $8D,$00,$80,$A0,$12,$A2,$58,$8C,$09,$80,$8E,$4F,$6F,$A0,$0B,$A2
	.byte $59,$84,$CF,$86,$D0,$A2,$00,$8E,$0B,$80,$60,$AD,$00,$80,$D0,$27
	.byte $A9,$FD,$85,$E1,$4C,$A2,$AB,$20,$E7,$AB,$A2,$11,$A9,$00,$9D,$83
	.byte $59,$9D,$FB,$59,$BD,$D8,$6B,$9D,$AB,$59,$BD,$BB,$6B,$9D,$D3,$59
	.byte $CA,$10,$E9,$8E,$4F,$6F,$60,$AD,$00,$D3,$29,$04,$D0,$1F,$AD,$4F
	.byte $6F,$C9,$58,$F0,$18,$38,$E9,$04,$8D,$4F,$6F,$C9,$9B,$B0,$03,$CE
	.byte $0B,$80,$A5,$CF,$38,$E9,$01,$85,$CF,$B0,$02,$C6,$D0,$23,$04,$26
	.byte $08,$D0,$1B,$23,$04,$26,$C8,$F0,$14,$18,$69,$23,$05,$26,$9F,$B0
	.byte $03,$EE,$0B,$80,$18,$E6,$CF,$D0,$02,$E6,$23,$05,$22,$01,$D0,$21
	.byte $AD,$09,$80,$C9,$12,$F0,$1A,$38,$E9,$08,$8D,$09,$23,$05,$41,$28
	.byte $23,$07,$41,$0B,$80,$38,$E9,$12,$8D,$0B,$80,$23,$04,$28,$02,$23
	.byte $06,$28,$62,$F0,$1A,$18,$69,$23,$06,$28,$23,$04,$EF,$CF,$90,$23
	.byte $04,$47,$0B,$80,$18,$69,$23,$05,$28,$84,$02,$F0,$03,$4C,$B1,$AA
	.byte $23,$04,$73,$9F,$90,$6F,$A0,$00,$B1,$CF,$C9,$34,$D0,$0E,$23,$86
	.byte $46,$09,$23,$44,$F7,$4C,$B1,$AA,$C9,$33,$D0,$17,$AD,$7F,$59,$C9
	.byte $11,$B0,$23,$04,$2B,$CE,$7F,$59,$A9,$32,$85,$E1,$20,$A2,$AB,$23
	.byte $04,$1B,$38,$23,$44,$C5,$8D,$00,$80,$A9,$96,$85,$E1,$20,$B1,$AA
	.byte $4C,$A2,$23,$4C,$08,$4E,$23,$4D,$08,$A2,$FF,$86,$E1,$23,$44,$0C
	.byte $23,$04,$65,$8D,$46,$23,$04,$59,$23,$4C,$BD,$AC,$0B,$80,$23,$44
	.byte $B4,$B0,$0A,$A0,$00,$AD,$46,$5A,$91,$CF,$4C,$B1,$AA,$23,$07,$0A
	.byte $23,$05,$1A,$29,$1F,$09,$60,$CD,$46,$5A,$23,$05,$AD,$23,$05,$11
	.byte $22,$05,$4A,$18,$69,$C8,$A8,$A9,$00,$91,$CB,$23,$07,$21,$91,$CB
	.byte $A9,$02,$20,$C3,$AA,$20,$DD,$AA,$AE,$73,$6F,$DE,$00,$6F,$D0,$3D
	.byte $A9,$00,$9D,$18,$6F,$A9,$82,$23,$45,$A2,$AD,$75,$6F,$D0,$08,$A9
	.byte $40,$23,$06,$21,$23,$0B,$A4,$EA,$23,$0D,$A4,$23,$04,$CA,$FF,$85
	.byte $E1,$8D,$4F,$6F,$60,$A2,$23,$84,$78,$BD,$9E,$7A,$23,$84,$7B,$E8
	.byte $E0,$18,$D0,$F4,$60,$18,$F8,$6D,$11,$80,$8D,$11,$80,$AD,$10,$80
	.byte $69,$00,$8D,$10,$80,$AD,$0F,$23,$04,$08,$0F,$80,$D8,$60,$AD,$0F
	.byte $80,$22,$04,$4A,$09,$10,$8D,$85,$5C,$AD,$0F,$80,$29,$1F,$09,$10
	.byte $8D,$86,$5C,$AD,$10,$23,$07,$15,$87,$23,$04,$0B,$23,$05,$15,$88
	.byte $5C,$AD,$11,$23,$07,$15,$89,$23,$04,$0B,$23,$05,$15,$8A,$5C,$60
	.byte $23,$4C,$09,$8D,$4E,$AB,$8D,$82,$AB,$23,$89,$CC,$04,$23,$87,$CC
	.byte $0D,$22,$05,$4A,$84,$E8,$A8,$B9,$C8,$5D,$A4,$E8,$09,$60,$23,$84
	.byte $C7,$E6,$23,$94,$C7,$CF,$60,$A2,$05,$23,$30,$32,$A9,$00,$8D,$75
	.byte $6F,$23,$D3,$47,$23,$05,$7B,$23,$44,$79,$D1,$CD,$F0,$05,$EE,$75
	.byte $6F,$23,$04,$43,$EE,$23,$14,$43,$D7,$E6,$E1,$23,$07,$77,$23,$25
	.byte $2E,$23,$85,$66,$38,$F0,$0D,$AE,$73,$6F,$38,$AD,$75,$6F,$FD,$00
	.byte $6F,$8D,$75,$6F,$A9,$00,$8D,$17,$80,$8D,$18,$80,$0E,$75,$6F,$90
	.byte $0A,$A9,$01,$8D,$17,$80,$A9,$28,$23,$07,$0F,$13,$18,$F8,$AD,$18
	.byte $80,$69,$64,$8D,$18,$80,$AD,$17,$23,$44,$73,$17,$80,$D8,$23,$0B
	.byte $18,$32,$23,$17,$18,$16,$23,$17,$18,$08,$23,$17,$18,$04,$23,$17
	.byte $18,$02,$23,$17,$18,$01,$23,$0C,$18,$A9,$01,$8D,$15,$80,$F8,$38
	.byte $AD,$11,$80,$ED,$18,$23,$87,$24,$ED,$17,$80,$23,$86,$25,$E9,$23
	.byte $84,$25,$AD,$15,$80,$E9,$00,$D8,$D0,$0B,$A9,$23,$04,$0D,$8D,$10
	.byte $23,$04,$24,$20,$DD,$AA,$E6,$E1,$23,$4D,$FC,$23,$49,$7B,$0A,$23
	.byte $48,$4D,$23,$44,$46,$F5,$23,$54,$46,$DE,$E6,$E1,$60,$AD,$00,$80
	.byte $F0,$05,$23,$C4,$C3,$02,$E6,$E1,$60,$20,$20,$AB,$23,$04,$06,$6E
	.byte $AB,$A9,$28,$85,$E1,$60,$A5,$E2,$C9,$01,$F0,$70,$C9,$FF,$D0,$03
	.byte $4C,$8A,$AE,$C9,$14,$D0,$03,$4C,$CE,$AE,$C9,$0A,$D0,$03,$4C,$2A
	.byte $AF,$C9,$1E,$D0,$03,$4C,$34,$AF,$C9,$02,$D0,$03,$4C,$21,$AE,$C9
	.byte $FE,$D0,$03,$4C,$66,$AF,$C9,$28,$D0,$03,$4C,$5A,$AF,$C9,$33,$D0
	.byte $03,$4C,$71,$B2,$C9,$34,$D0,$03,$4C,$AA,$B3,$C9,$35,$D0,$03,$4C
	.byte $E5,$B3,$C9,$36,$D0,$03,$4C,$F2,$B3,$C9,$37,$D0,$03,$4C,$F8,$B3
	.byte $C9,$83,$23,$06,$23,$84,$D0,$03,$4C,$0A,$B1,$C9,$97,$23,$06,$0E
	.byte $98,$23,$04,$07,$B0,$AC,$74,$6F,$B9,$00,$6F,$D0,$1E,$A9,$88,$8D
	.byte $9A,$6A,$A9,$70,$8D,$3F,$6F,$A9,$95,$8D,$1B,$80,$20,$7F,$AE,$A9
	.byte $FF,$8D,$74,$6F,$85,$E2,$85,$E4,$4C,$8A,$AE,$CC,$73,$6F,$D0,$04
	.byte $A9,$60,$D0,$DB,$20,$AA,$B1,$E6,$E2,$60,$20,$F8,$B1,$A2,$0F,$AC
	.byte $25,$6F,$A9,$00,$99,$78,$7E,$C8,$CA,$10,$F9,$AD,$74,$6F,$22,$04
	.byte $0A,$A8,$A2,$00,$B9,$00,$68,$C9,$40,$90,$02,$09,$20,$29,$3F,$9D
	.byte $A8,$5B,$C8,$E8,$E0,$0B,$D0,$EC,$A9,$10,$8D,$50,$5C,$A9,$00,$8D
	.byte $FE,$5B,$A9,$19,$8D,$37,$5B,$8D,$38,$5B,$8D,$39,$5B,$A9,$F4,$8D
	.byte $07,$80,$A9,$0A,$85,$E2,$23,$06,$74,$72,$8D,$1B,$23,$C4,$C7,$E4
	.byte $4C,$7F,$AE,$A0,$08,$A2,$00,$8C,$4C,$6F,$8E,$4D,$6F,$60,$A5,$E4
	.byte $C9,$FF,$D0,$08,$AD,$85,$02,$F0,$38,$E6,$E4,$60,$AD,$85,$02,$D0
	.byte $30,$A9,$00,$85,$E2,$A9,$3B,$8D,$1B,$80,$8D,$6E,$6F,$A9,$74,$8D
	.byte $3F,$6F,$AD,$7E,$7A,$8D,$4C,$6F,$AD,$7F,$7A,$8D,$4D,$6F,$23,$05
	.byte $B3,$A2,$18,$AC,$0A,$80,$A9,$00,$99,$00,$23,$05,$9A,$60,$EE,$07
	.byte $80,$AD,$07,$80,$D0,$09,$A9,$1E,$85,$E2,$A9,$E7,$23,$04,$75,$00
	.byte $85,$E9,$AD,$74,$23,$45,$BE,$EA,$A9,$C3,$85,$EB,$A9,$5A,$85,$EC
	.byte $23,$45,$BE,$E9,$C9,$20,$90,$14,$AD,$07,$80,$29,$10,$0A,$0A,$0A
	.byte $8D,$08,$80,$B1,$EB,$29,$7F,$4D,$08,$80,$91,$EB,$88,$10,$E3,$A5
	.byte $E9,$23,$44,$D0,$E9,$A5,$EB,$23,$44,$D0,$EB,$90,$02,$E6,$EC,$CA
	.byte $10,$CC,$23,$04,$5C,$D0,$04,$A9,$14,$85,$E2,$23,$05,$0A,$FA,$A9
	.byte $28,$85,$E2,$A9,$01,$8D,$01,$80,$A0,$8A,$A2,$58,$8C,$0A,$80,$8E
	.byte $59,$6F,$A0,$C3,$A2,$5A,$84,$D3,$86,$D4,$A2,$00,$8E,$0C,$80,$60
	.byte $AD,$01,$80,$D0,$27,$A9,$FD,$85,$E2,$4C,$2C,$B2,$20,$71,$B2,$A2
	.byte $11,$A9,$00,$9D,$3B,$5B,$9D,$B3,$5B,$BD,$D8,$6B,$9D,$63,$5B,$BD
	.byte $BB,$6B,$9D,$8B,$5B,$CA,$10,$E9,$8E,$59,$6F,$60,$AD,$00,$D3,$29
	.byte $40,$D0,$1F,$AD,$59,$6F,$C9,$58,$F0,$18,$38,$E9,$04,$8D,$59,$6F
	.byte $C9,$9B,$B0,$03,$CE,$0C,$80,$A5,$D3,$38,$E9,$01,$85,$D3,$B0,$02
	.byte $C6,$D4,$23,$04,$26,$80,$D0,$1B,$23,$04,$26,$C8,$F0,$14,$18,$69
	.byte $23,$05,$26,$9F,$B0,$03,$EE,$0C,$80,$18,$E6,$D3,$D0,$02,$E6,$23
	.byte $05,$22,$10,$D0,$21,$AD,$0A,$80,$C9,$8A,$F0,$1A,$38,$E9,$08,$8D
	.byte $0A,$23,$05,$41,$28,$23,$07,$41,$0C,$80,$38,$E9,$12,$8D,$0C,$80
	.byte $23,$04,$28,$20,$23,$06,$28,$DA,$F0,$1A,$18,$69,$23,$06,$28,$23
	.byte $04,$EF,$D3,$90,$23,$04,$47,$0C,$80,$18,$69,$23,$05,$28,$85,$02
	.byte $F0,$03,$4C,$3B,$B1,$23,$04,$73,$9F,$90,$6F,$A0,$00,$B1,$D3,$C9
	.byte $34,$D0,$0E,$23,$86,$48,$09,$23,$44,$EB,$4C,$3B,$B1,$C9,$33,$D0
	.byte $17,$AD,$37,$5B,$C9,$11,$B0,$23,$04,$2B,$CE,$37,$5B,$A9,$32,$85
	.byte $E2,$20,$2C,$B2,$23,$04,$1B,$38,$23,$44,$C5,$8D,$01,$80,$A9,$96
	.byte $85,$E2,$20,$3B,$B1,$4C,$2C,$23,$4C,$08,$4E,$23,$4D,$08,$A2,$FF
	.byte $86,$E2,$23,$44,$0C,$23,$04,$65,$8D,$FE,$5B,$4C,$3B,$B1,$A9,$00
	.byte $85,$CD,$23,$47,$BD,$CE,$AC,$0C,$80,$B1,$CD,$C9,$20,$B0,$0A,$A0
	.byte $00,$AD,$FE,$5B,$91,$D3,$4C,$3B,$B1,$23,$07,$0A,$23,$05,$1A,$23
	.byte $C4,$8C,$CD,$FE,$5B,$23,$05,$AD,$23,$05,$11,$22,$05,$4A,$18,$69
	.byte $C8,$A8,$A9,$00,$91,$CD,$23,$07,$21,$91,$CD,$A9,$02,$20,$4D,$B1
	.byte $20,$67,$B1,$AE,$74,$6F,$DE,$00,$6F,$D0,$3D,$A9,$00,$9D,$18,$6F
	.byte $A9,$82,$23,$45,$A2,$AD,$76,$6F,$D0,$08,$A9,$40,$23,$06,$21,$23
	.byte $0B,$A4,$EA,$23,$0D,$A4,$23,$04,$CA,$FF,$85,$E2,$8D,$59,$6F,$60
	.byte $A2,$00,$AC,$0A,$80,$BD,$9E,$7A,$23,$84,$7B,$E8,$E0,$18,$D0,$F4
	.byte $60,$18,$F8,$6D,$14,$80,$8D,$14,$80,$AD,$13,$80,$69,$00,$8D,$13
	.byte $80,$AD,$12,$23,$04,$08,$12,$80,$D8,$60,$AD,$12,$80,$22,$04,$4A
	.byte $09,$10,$8D,$D5,$5C,$AD,$12,$80,$29,$1F,$09,$10,$8D,$D6,$5C,$AD
	.byte $13,$23,$07,$15,$D7,$23,$04,$0B,$23,$05,$15,$D8,$5C,$AD,$14,$23
	.byte $07,$15,$D9,$23,$04,$0B,$23,$05,$15,$DA,$5C,$60,$23,$8C,$C6,$8D
	.byte $D8,$B1,$8D,$0C,$B2,$23,$89,$CC,$04,$23,$87,$CC,$0D,$22,$05,$4A
	.byte $84,$E8,$A8,$B9,$C8,$64,$A4,$E8,$09,$60,$23,$84,$C7,$E6,$23,$94
	.byte $C7,$CF,$60,$A2,$05,$23,$30,$32,$A9,$00,$8D,$76,$6F,$23,$D3,$47
	.byte $23,$05,$7B,$23,$44,$79,$D1,$EB,$F0,$05,$EE,$76,$6F,$23,$04,$43
	.byte $EE,$23,$14,$43,$D7,$E6,$E2,$23,$07,$77,$23,$25,$2E,$23,$85,$66
	.byte $38,$F0,$0D,$AE,$74,$6F,$38,$AD,$76,$6F,$FD,$00,$6F,$8D,$76,$6F
	.byte $A9,$00,$8D,$17,$80,$8D,$18,$80,$0E,$76,$6F,$90,$0A,$A9,$01,$8D
	.byte $17,$80,$A9,$28,$23,$07,$0F,$13,$18,$F8,$AD,$18,$80,$69,$64,$8D
	.byte $18,$80,$AD,$17,$23,$44,$73,$17,$80,$D8,$23,$0B,$18,$32,$23,$17
	.byte $18,$16,$23,$17,$18,$08,$23,$17,$18,$04,$23,$17,$18,$02,$23,$17
	.byte $18,$01,$23,$0C,$18,$A9,$01,$8D,$15,$80,$F8,$38,$AD,$14,$80,$ED
	.byte $18,$23,$87,$24,$ED,$17,$80,$23,$86,$25,$E9,$23,$84,$25,$AD,$15
	.byte $80,$E9,$00,$D8,$D0,$0B,$A9,$23,$04,$0D,$8D,$13,$23,$04,$24,$20
	.byte $67,$B1,$E6,$E2,$23,$4D,$FC,$23,$49,$7B,$0A,$23,$48,$4D,$23,$44
	.byte $46,$F5,$23,$54,$46,$DE,$E6,$E2,$60,$AD,$01,$80,$F0,$05,$23,$C4
	.byte $C3,$02,$E6,$E2,$60,$20,$AA,$23,$04,$4E,$20,$F8,$B1,$A9,$28,$85
	.byte $E2,$60,$01,$40,$00,$05,$90,$00,$06,$64,$00,$15,$A4,$00,$16,$A9
	.byte $00,$19,$A9,$00,$16,$AA,$00,$0A,$23,$05,$06,$23,$04,$0C,$A9,$23
	.byte $04,$18,$06,$64,$23,$04,$24,$01,$40,$22,$04,$00,$23,$0F,$2F,$49
	.byte $A9,$00,$46,$AA,$00,$02,$23,$05,$06,$49,$23,$22,$2F,$51,$A9,$00
	.byte $52,$AA,$00,$40,$23,$05,$06,$51,$23,$22,$2F,$58,$A9,$00,$54,$AA
	.byte $00,$50,$29,$23,$04,$06,$58,$23,$22,$2F,$5A,$29,$00,$56,$2A,$00
	.byte $58,$09,$23,$04,$06,$5A,$29,$23,$21,$2F,$59,$89,$00,$56,$8A,$00
	.byte $5A,$01,$23,$04,$06,$59,$89,$23,$22,$2F,$A1,$00,$56,$A2,$00,$5A
	.byte $80,$23,$04,$06,$59,$A1,$23,$22,$2F,$A8,$00,$56,$A8,$00,$5A,$A0
	.byte $23,$04,$06,$59,$A8,$23,$10,$2F,$05,$00,$50,$00,$01,$64,$00,$01
	.byte $99,$00,$05,$69,$00,$05,$AA,$40,$06,$6A,$40,$05,$AA,$80,$02,$AA
	.byte $23,$04,$06,$23,$05,$0C,$40,$05,$69,$23,$04,$1E,$01,$64,$00,$00
	.byte $50,$23,$11,$2E,$12,$6A,$40,$11,$AA,$80,$00,$AA,$23,$04,$06,$12
	.byte $23,$21,$2E,$14,$6A,$40,$14,$AA,$80,$10,$2A,$23,$04,$06,$14,$23
	.byte $21,$2E,$16,$2A,$40,$15,$2A,$80,$14,$0A,$23,$04,$06,$16,$2A,$23
	.byte $21,$2E,$8A,$40,$15,$8A,$80,$16,$02,$23,$05,$06,$8A,$23,$21,$2E
	.byte $62,$40,$15,$A2,$80,$16,$80,$23,$05,$06,$62,$23,$21,$2E,$68,$40
	.byte $15,$A8,$80,$16,$A0,$00,$23,$04,$06,$68,$23,$21,$2E,$6A,$00,$15
	.byte $AA,$00,$16,$A8,$23,$05,$06,$6A,$23,$04,$12,$23,$0E,$2E,$14,$00
	.byte $00,$59,$00,$00,$66,$40,$01,$5A,$40,$01,$6A,$90,$01,$9A,$90,$01
	.byte $6A,$A0,$00,$AA,$23,$04,$06,$23,$05,$0C,$90,$01,$5A,$40,$00,$66
	.byte $40,$23,$04,$24,$14,$23,$11,$2E,$04,$9A,$90,$04,$6A,$A0,$00,$2A
	.byte $23,$04,$06,$04,$23,$21,$2E,$05,$1A,$90,$05,$2A,$A0,$04,$0A,$23
	.byte $04,$06,$05,$1A,$23,$21,$2E,$8A,$90,$05,$4A,$A0,$05,$02,$23,$05
	.byte $06,$8A,$23,$21,$2E,$A2,$90,$05,$62,$A0,$05,$80,$23,$05,$06,$A2
	.byte $23,$21,$2E,$98,$90,$05,$68,$A0,$05,$A0,$10,$23,$04,$06,$98,$23
	.byte $21,$2E,$9A,$10,$05,$6A,$20,$05,$A8,$00,$23,$04,$06,$9A,$10,$23
	.byte $21,$2E,$80,$05,$6A,$80,$05,$AA,$00,$23,$04,$06,$9A,$80,$23,$11
	.byte $2E,$05,$00,$00,$16,$40,$00,$19,$90,$00,$56,$90,$00,$5A,$A4,$00
	.byte $66,$A4,$00,$5A,$A8,$00,$2A,$23,$05,$06,$23,$04,$0C,$A4,$23,$04
	.byte $18,$19,$90,$23,$04,$24,$05,$23,$11,$2E,$01,$26,$A4,$01,$1A,$A8
	.byte $00,$0A,$23,$04,$06,$01,$26,$23,$21,$2E,$46,$A4,$01,$4A,$A8,$01
	.byte $02,$23,$05,$06,$46,$23,$21,$2E,$62,$A4,$01,$52,$A8,$01,$40,$23
	.byte $05,$06,$62,$23,$21,$2E,$68,$A4,$01,$58,$A8,$01,$60,$24,$23,$04
	.byte $06,$68,$23,$21,$2E,$66,$24,$01,$5A,$28,$01,$68,$04,$23,$04,$06
	.byte $66,$24,$23,$21,$2E,$84,$01,$5A,$88,$01,$6A,$00,$23,$04,$06,$66
	.byte $84,$23,$21,$2E,$A0,$01,$5A,$A0,$01,$6A,$80,$23,$04,$06,$66,$A0
	.byte $23,$0F,$2E,$04,$00,$FC,$3F,$FF,$F0,$0F,$FF,$F0,$03,$FF,$C0,$03
	.byte $FF,$C0,$00,$23,$07,$03,$F0,$23,$08,$09,$23,$04,$03,$03,$23,$04
	.byte $1E,$F0,$0F,$FF,$FC,$3F,$22,$04,$FF,$23,$0F,$2F,$30,$23,$05,$03
	.byte $FC,$23,$08,$09,$23,$20,$2F,$0C,$23,$05,$03,$3F,$23,$08,$09,$23
	.byte $20,$2F,$03,$23,$05,$03,$0F,$C0,$23,$07,$09,$23,$20,$2F,$00,$C0
	.byte $23,$04,$03,$03,$F0,$23,$07,$09,$23,$21,$2F,$30,$23,$05,$03,$FC
	.byte $23,$07,$09,$23,$21,$2F,$0C,$23,$05,$03,$3F,$23,$07,$09,$23,$21
	.byte $2F,$03,$23,$05,$03,$0F,$23,$07,$09,$23,$11,$2F,$22,$80,$00

; End of cartridge image.


; ---- segment 31: $0500-$0507 (8 bytes) ----
; STAGE 8 (final) depacker config — decoded:
;   $20/$21 = $A000   input start  (= where seg 30 was loaded)
;   $22/$23 = $BC00   output end   → output ends in $A000..$BBFF
;                     (right up to where the credit screen lived;
;                     the new seg 35 will overwrite $BC00..$BF2C
;                     afterwards)
;   $24/$25 = $AE3F   input end
;   $26     = $60     pass-selector B + C
;   $27     = $5E     expected sum
	org $0500

s31_L_0500
	brk
	.byte $A0,$00,$BC,$3F,$AE,$60,$5E

; End of cartridge image.


; ---- segment 32: $02E2-$02E3 (2 bytes) ----
; Trigger STAGE-8 (last) decompression.  After this, decompression
; phase is over and the program-proper image is in place across
; the full $2080..$BBFF + $C000..$FFFF (bank-swapped) address span.
	org $02E2
	.word $0519 ; INITAD

; ---- segment 33: $0480-$06FF (640 bytes) ----
; POST-DECOMPRESSION INITIALISATION.
;
; By the time this segment loads, the depacker is no longer needed —
; segment 33 OVERWRITES the depacker's ring-buffer area ($0500..) AND
; the depacker code body ($0519..$06EF).  It also contains the new
; display list at $0605 and various data tables.
;
; This segment is loaded passively (no INITAD/RUNAD) — its code at
; $0480 is the runtime initialisation routine that segment 35's
; $BF00 trampoline jumps into via the main entry at $8464 once the
; full image is in memory.
;
; The init code at $0480 (recognisable by the disasm starting with
; `lda #$03` followed by a JSR into segment 34's address range):
;   - calls $0FA0 (a setup routine living in segment 34) with A=$03
;   - clears $08F1/$08F2 (game state flags), calls $0E67 (more init)
;   - silences GTIA P/M ($D008..$D00B = HPOSP/M; $D00D = M0PL etc.)
;     and POKEY ($D40E/$D400 typo for AUDF/AUDC; effectively kills
;     sound + ANTIC DMA so the new display can be built quietly)
;   - sets up zero-page work pointers $CB/CC := $FC, $CD/CE := $7B00
;     (display buffer being cleared below)
;   - installs new SDLSTL/H ($0230/$0231) := $0605 (display list at
;     end of this segment), VDSLST ($0200/$0201) := $0B25 (DLI
;     handler — inside segment 34's range)
;   - copies 9 bytes from $0628 (within this segment) to $02C0..$02C8
;     — these are the boot colour shadows (PCOLR0..3, COLOR0..4)
;   - CHBAS ($02F4) := $3C → charset at $3C00 (inside the decoded
;     stage-4 output area $2080..$3FFF)
;   - clears the 1.25 KB display buffer at $7B00..$7FFF (5 pages,
;     unrolled inner loop) — that's playfield + P/M data area
;   - more pokes ($D407 stray write, $D01D=GRACTL=$03 to enable both
;     players + missiles, $022F=SDMCTL shadow = $3E for normal
;     playfield + P/M DMA, $026F=GPRIOR shadow)
;   - copies $08C4..$08C7 → $08C0..$08C3 (probably copy-on-init of
;     mutable state from a "saved defaults" block)
;   - SIZEM ($D00C) := $FF (all missiles double-width — typical
;     when missiles are repurposed as a fifth player)
;   - falls through into more initialisation loops (font/screen
;     fill, etc.)
;
; The data after the code block (starting around $0628) contains
; the colour-shadow defaults, sundry tables, and finally the
; display list at $0605 onwards.
	org $0480

s33_L_0480
	lda #$03
	jsr $0FA0
	lda #$00
	sta $08F1
	sta $08F2
	jsr $0E67
	lda #$00
	sta $08EE
	ldx #$04
s33_L_0497
	sta $D00D,x
	dex
	bpl s33_L_0497
	sta $D40E
	sta $D400
	sta $D0
	sta $1C
	sta $D008
	sta $D009
	sta $D00A
	sta $D00B
	lda #$01
	sta $1D
	lda #$FC
	sta $CC
	sta $CB
	lda #$53
	sta $20
	lda #$00
	sta $CD
	lda #$7B
	sta $CE
	lda #$05
	sta $0230
	lda #$06
	sta $0231
	lda #$25
	sta $0200
	lda #$0B
	sta $0201
	ldx #$08
s33_L_04DF
	lda s33_L_0628,x
	sta $02C0,x
	dex
	bpl s33_L_04DF
	lda #$3C
	sta $02F4
	lda #$00
	ldx #$FF
s33_L_04F1
	sta $7B00,x
	sta $7C00,x
	sta $7D00,x
	sta $7E00,x
	sta $7F00,x
	dex
	bne s33_L_04F1
	jsr $0B7C
	lda #$78
	sta $D407
	lda #$03
	sta $D01D
	lda #$3E
	sta $022F
	lda #$11
	sta $026F
	ldx #$03
s33_L_051C
	lda $08C4,x
	sta $08C0,x
	dex
	bpl s33_L_051C
	lda #$FF
	sta $D00C
	ldx #$1B
s33_L_052C
	ldy #$00
s33_L_052E
	lda $800F,y
	cmp $08A2,x
	beq s33_L_054F
	bcc s33_L_0545
s33_L_0538
	dex
	dey
	bpl s33_L_0538
	dex
	dex
	bpl s33_L_052C
	ldx #$00
	jmp $0C59
s33_L_0545
	dex
	dey
	bne s33_L_0545
	inx
	inx
	inx
	jmp $0C59
s33_L_054F
	inx
	iny
	cpy #$03
	bne s33_L_052E
s33_L_0555
	dex
	dey
	bne s33_L_0555
	dex
	dex
	dex
	jmp s33_L_052C
	.byte $90,$15,$A2,$03,$A9,$00,$9D,$C0,$08,$CA,$10,$FA,$20,$5B,$0E,$A9
	.byte $FF,$8D,$F1,$08,$4C,$7E,$05,$20,$DB,$0C,$A9,$00,$8D,$F1,$08,$A9
	.byte $06,$A0,$7F,$A2,$0A,$20,$5C,$E4,$A9,$40,$8D,$0E,$D4,$A5,$CB,$D0
	.byte $FC,$A9,$C0,$8D,$0E,$D4,$20,$16,$0D,$AD,$F1,$08,$D0,$07,$A9,$53
	.byte $85,$20,$20,$AE,$0D,$EE,$F2,$08,$AD,$F2,$08,$C9,$02,$F0,$06,$20
	.byte $82,$0E,$4C,$90,$04,$A2,$03,$A9,$00,$8D,$11,$D0,$9D,$C0,$08,$CA
	.byte $10,$FA,$20,$5B,$0E,$20,$DB,$0E,$20,$3C,$0F,$AD,$84,$02,$F0,$0F
	.byte $AD,$85,$02,$F0,$0A,$AD,$1F,$D0,$29,$01,$F0,$03,$4C,$CA,$05,$20
	.byte $3C,$0F,$A9,$00,$8D,$00,$D4,$8D,$2F,$02,$8D,$0E,$D4,$A9,$06,$A0
	.byte $5F,$A2,$E4,$20,$5C,$E4,$A9,$40,$8D,$0E,$D4,$A2,$07,$A9,$00,$9D
	.byte $00,$D0,$CA,$10,$FA,$60,$F0,$F0,$C4,$31,$06,$F0,$F0,$84,$F0,$84
	.byte $F0,$84,$F0,$84,$F0,$84,$F0,$84,$F0,$84,$F0,$84,$F0,$84,$F0,$84
	.byte $F0,$F0,$F0,$F0,$70,$06,$41,$05,$06
s33_L_0628
	.byte $0F,$0F,$0F,$0F,$04,$08,$0A,$14,$00,$00,$00,$34,$28,$25,$00,$22
	.byte $25,$33,$34,$33,$00,$2F,$26,$00,$25,$2C,$25,$23,$34,$32,$2F,$2E
	.byte $29,$23,$33,$00,$33,$30,$25,$23,$29,$21,$2C,$29,$33,$34,$33,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$10,$10,$10,$11,$10,$10
	.byte $10,$00,$00,$00,$2D,$21,$27,$2E,$35,$33,$33,$2F,$26,$34,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$10,$10,$10,$10,$19,$10,$10,$00,$00,$00,$38,$2C,$0D,$33
	.byte $2F,$26,$34,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$10,$10,$10,$10,$18,$10
	.byte $10,$00,$00,$00,$2A,$21,$2B,$35,$22,$00,$28,$35,$33,$21,$2B,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$10,$10,$10,$10,$17,$10,$10,$00,$00,$00,$27,$29,$3A,$2D
	.byte $2F,$00,$2D,$21,$27,$29,$23,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00

; End of cartridge image.


; ---- segment 34: $0A00-$21FF (6144 bytes) ----
; MAIN-INIT CODE BANK + DATA TABLES (6 KB, $0A00..$21FF).
;
; This segment overwrites stage-4's compressed-payload area ($2080
; onwards) and the depacker-config buffer ($0500..) was already
; clobbered by segment 33.  By now everything decompresses-related
; is gone and this segment supplies the routines that segment 33's
; init code at $0480 calls into.
;
; Known entry points (from segment 33 and from segment 35's
; trampoline):
;   $0B25    Display List Interrupt handler (VDSLST → $0B25 from
;            segment 33's init: `LDA #$25 / STA $0200 ; LDA #$0B
;            / STA $0201`).
;   $0E67    init helper, called from segment 33 ($0480)
;   $0FA0    init helper, called from segment 33 with A = $03
;            (probably a per-page-number setup of fonts/colours)
;
; The data half of this segment (later pages, $1000..$21FF) holds
; the text strings, colour ramps, P/M shapes, and similar tables
; that the demo's UI uses.  Visible text inside the data includes
; song titles, menu options, and the "Inside" wordmark in big-font
; cells.  (Full inline annotation of this 6 KB block is deferred —
; it would more than triple the size of this file and requires per-
; routine emulator inspection.)
	org $0A00

s34_L_0A00
	brk
	.byte $00,$7C,$00,$00,$00,$00,$18,$18,$18,$18,$08,$00,$18,$00,$00,$00
	.byte $00,$00,$00,$18,$18,$00,$00,$18,$30,$7E,$30,$18,$00,$00,$00,$06
	.byte $36,$66,$FC,$60,$30,$00,$07,$07,$05,$05,$07,$07,$07,$00,$02,$06
	.byte $02,$02,$02,$07,$07,$00,$07,$07,$01,$07,$04,$07,$07,$00,$07,$07
	.byte $01,$07,$01,$07,$07,$00,$04,$04,$05,$05,$07,$07,$01,$00,$07,$07
	.byte $04,$07,$01,$07,$07,$00,$07,$07,$04,$07,$05,$07,$07,$00,$07,$07
	.byte $01,$01,$01,$01,$01,$00,$07,$07,$05,$07,$05,$07,$07,$00,$07,$07
	.byte $05,$07,$01,$01,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$AD,$30
	.byte $02,$8D,$02,$D4,$AD,$31,$02,$8D,$03,$D4,$AD,$F4,$02,$8D,$09,$D4
	.byte $AD,$6F,$02,$8D,$1B,$D0,$AD,$2F,$02,$8D,$00,$D4,$A9,$00,$85,$CB
	.byte $20,$B4,$0E,$A2,$08,$BD,$C0,$02,$9D,$12,$D0,$CA,$10,$F7,$A5,$20
	.byte $8D,$00,$D0,$18,$69,$08,$8D,$01,$D0,$69,$08,$8D,$02,$D0,$69,$08
	.byte $8D,$03,$D0,$A4,$21,$A2,$0A,$BD,$C8,$08,$99,$00,$7C,$BD,$D1,$08
	.byte $99,$00,$7D,$BD,$DA,$08,$99,$00,$7E,$BD,$E3,$08,$99,$00,$7F,$88
	.byte $CA,$10,$E4,$A2,$03,$BD,$C0,$08,$9D,$04,$D0,$CA,$10,$F7,$A5,$D0
	.byte $D0,$03,$20,$9C,$0B,$20,$EC,$0B,$20,$01,$0E,$AD,$11,$D0,$8D,$84
	.byte $02,$AD,$10,$D0,$8D,$85,$02,$AD,$EE,$08,$F0,$08,$AD,$F3,$08,$D0
	.byte $0E,$20,$2D,$0E,$20,$7F,$24,$A9,$08,$8D,$1F,$D0,$4C,$62,$E4,$CE
	.byte $F3,$08,$10,$F0,$48,$84,$00,$86,$01,$A4,$CB,$BE,$4D,$08,$B9,$65
	.byte $08,$8C,$0A,$D4,$8D,$19,$D0,$8E,$16,$D0,$CA,$CA,$8E,$18,$D0,$E6
	.byte $CB,$A5,$CB,$C9,$1C,$D0,$2E,$A9,$04,$8D,$16,$D0,$A0,$07,$8D,$0A
	.byte $D4,$88,$10,$FA,$A9,$E0,$8D,$09,$D4,$A9,$00,$8D,$04,$D0,$8D,$05
	.byte $D0,$8D,$06,$D0,$8D,$07,$D0,$A0,$06,$B9,$00,$09,$8D,$0A,$D4,$8D
	.byte $16,$D0,$88,$10,$F4,$A4,$00,$A6,$01,$68,$40,$A6,$CC,$BD,$27,$09
	.byte $A0,$07,$91,$CD,$88,$10,$FB,$A5,$CD,$18,$69,$08,$85,$CD,$E6,$CC
	.byte $A5,$CC,$C9,$1C,$D0,$E5,$A9,$FC,$85,$CC,$60,$AD,$F0,$08,$48,$29
	.byte $01,$D0,$22,$A9,$01,$85,$1C,$A5,$1C,$C5,$1D,$F0,$02,$E6,$CC,$A9
	.byte $01,$85,$1D,$A9,$08,$85,$D0,$A9,$04,$85,$D1,$A9,$F8,$85,$CD,$A9
	.byte $7B,$85,$CE,$68,$60,$68,$29,$02,$D0,$20,$A9,$FF,$85,$1C,$A5,$1C
	.byte $C5,$1D,$F0,$02,$C6,$CC,$A9,$FF,$85,$1D,$A9,$08,$85,$D0,$A9,$04
	.byte $85,$D1,$A9,$00,$85,$CD,$A9,$7B,$85,$CE,$60,$A5,$1C,$D0,$01,$60
	.byte $30,$36,$C6,$D1,$D0,$04,$A9,$04,$85,$D1,$A2,$00,$BD,$02,$7B,$9D
	.byte $00,$7B,$E8,$E0,$F8,$D0,$F5,$A5,$D1,$C9,$04,$D0,$1A,$A0,$07,$A5
	.byte $CC,$18,$69,$20,$AA,$BD,$27,$09,$91,$CD,$88,$10,$FB,$E6,$CC,$C6
	.byte $D0,$D0,$04,$A9,$00,$85,$1C,$60,$C6,$D1,$D0,$04,$A9,$04,$85,$D1
	.byte $A2,$F8,$BD,$00,$7B,$9D,$02,$7B,$CA,$D0,$F7,$A5,$D1,$C9,$04,$D0
	.byte $E6,$A0,$07,$A6,$CC,$BD,$27,$09,$91,$CD,$88,$10,$FB,$C6,$CC,$C6
	.byte $D0,$D0,$D4,$A9,$00,$85,$1C,$60,$86,$CF,$E0,$1B,$F0,$14,$E0,$1E
	.byte $F0,$70,$A2,$1A,$BD,$A2,$08,$9D,$A5,$08,$E4,$CF,$F0,$04,$CA,$4C
	.byte $65,$0C,$A6,$CF,$AD,$0F,$80,$9D,$A2,$08,$AD,$10,$80,$9D,$A3,$08
	.byte $AD,$11,$80,$9D,$A4,$08,$BD,$09,$09,$85,$1E,$BD,$0A,$09,$85,$1F
	.byte $BD,$0B,$09,$85,$21,$E0,$1B,$F0,$2C,$A9,$C0,$85,$CD,$A9,$07,$85
	.byte $CE,$A0,$00,$B1,$CD,$A0,$28,$91,$CD,$A5,$CD,$38,$E9,$01,$85,$CD
	.byte $A5,$CE,$E9,$00,$85,$CE,$A5,$CD,$C5,$1E,$D0,$06,$A5,$CE,$C5,$1F
	.byte $F0,$03,$4C,$A2,$0C,$A0,$27,$A9,$00,$91,$1E,$88,$10,$FB,$18,$4C
	.byte $5F,$05,$A9,$D7,$85,$21,$38,$4C,$5F,$05,$A0,$09,$AD,$0F,$80,$20
	.byte $01,$0D,$AD,$10,$80,$20,$01,$0D,$AD,$11,$80,$20,$01,$0D,$A9,$10
	.byte $91,$1E,$A5,$1E,$18,$69,$0F,$85,$1E,$A5,$1F,$69,$00,$85,$1F,$60
	.byte $48,$4A,$4A,$4A,$4A,$29,$0F,$09,$10,$91,$1E,$C8,$68,$29,$0F,$09
	.byte $10,$91,$1E,$C8,$60,$A9,$CA,$8D,$6D,$0D,$8D,$87,$0D,$8D,$8A,$0D
	.byte $A9,$08,$8D,$6E,$0D,$8D,$88,$0D,$8D,$8B,$0D,$AD,$0F,$80,$20,$57
	.byte $0D,$AD,$10,$80,$20,$57,$0D,$AD,$11,$80,$20,$57,$0D,$A9,$0A,$20
	.byte $57,$0D,$A9,$00,$8D,$EE,$08,$A5,$CF,$D0,$0A,$A9,$FF,$8D,$EE,$08
	.byte $A9,$50,$8D,$F3,$08,$60,$48,$29,$F0,$4A,$A8,$C8,$C8,$C8,$C8,$C8
	.byte $C8,$C8,$A2,$07,$B9,$27,$0A,$0A,$0A,$0A,$0A,$9D,$EE,$08,$88,$CA
	.byte $10,$F2,$68,$29,$0F,$0A,$0A,$0A,$A8,$C8,$C8,$C8,$C8,$C8,$C8,$C8
	.byte $A2,$07,$B9,$27,$0A,$1D,$EE,$08,$9D,$EE,$08,$88,$CA,$10,$F3,$AD
	.byte $6D,$0D,$18,$69,$09,$8D,$6D,$0D,$8D,$87,$0D,$8D,$8A,$0D,$AD,$6E
	.byte $0D,$69,$00,$8D,$6E,$0D,$8D,$88,$0D,$8D,$8B,$0D,$60,$20,$C6,$0E
	.byte $A0,$04,$A5,$1C,$D0,$FC,$AD,$84,$02,$D0,$F7,$A5,$CC,$18,$69,$10
	.byte $4A,$4A,$4A,$AA,$BD,$82,$08,$C9,$DB,$F0,$23,$C9,$5E,$D0,$0F,$88
	.byte $C0,$03,$D0,$02,$A0,$04,$A9,$00,$20,$F0,$0D,$4C,$B3,$0D,$C0,$10
	.byte $D0,$05,$20,$FB,$0D,$D0,$CB,$20,$F0,$0D,$C8,$4C,$B3,$0D,$60,$99
	.byte $E9,$07,$C9,$0E,$D0,$02,$A9,$0C,$91,$1E,$AD,$84,$02,$F0,$FB,$60
	.byte $E6,$22,$A5,$22,$29,$0F,$C9,$0F,$F0,$0B,$C9,$00,$D0,$0F,$A5,$22
	.byte $18,$69,$10,$85,$22,$AD,$01,$0E,$49,$20,$8D,$01,$0E,$A5,$22,$8D
	.byte $12,$D0,$8D,$13,$D0,$8D,$14,$D0,$8D,$15,$D0,$60,$C6,$20,$C6,$21
	.byte $C6,$21,$A5,$20,$C9,$2D,$F0,$04,$C9,$B4,$D0,$08,$AD,$2D,$0E,$49
	.byte $20,$8D,$2D,$0E,$A5,$21,$C9,$10,$F0,$04,$C9,$F2,$D0,$0B,$AD,$2F
	.byte $0E,$49,$20,$8D,$2F,$0E,$8D,$31,$0E,$60,$A2,$13,$BD,$FD,$07,$9D
	.byte $E9,$07,$CA,$10,$F7,$60,$A2,$13,$BD,$11,$08,$9D,$E9,$07,$CA,$10
	.byte $F7,$A9,$10,$8D,$FD,$0A,$A9,$EF,$8D,$9D,$0B,$A9,$08,$8D,$9E,$0B
	.byte $60,$A9,$01,$8D,$F2,$08,$A2,$13,$BD,$25,$08,$9D,$E9,$07,$CA,$10
	.byte $F7,$A9,$11,$8D,$FD,$0A,$A9,$F0,$8D,$9D,$0B,$A9,$08,$8D,$9E,$0B
	.byte $AD,$12,$80,$8D,$0F,$80,$AD,$13,$80,$8D,$10,$80,$AD,$14,$80,$8D
	.byte $11,$80,$60,$AD,$00,$D3,$48,$29,$0F,$8D,$EF,$08,$68,$4A,$4A,$4A
	.byte $4A,$8D,$F0,$08,$60,$20,$D5,$0E,$A2,$13,$BD,$39,$08,$9D,$E9,$07
	.byte $CA,$10,$F7,$60,$AD,$84,$02,$D0,$FB,$60,$A2,$0C,$BD,$6C,$06,$20
	.byte $1B,$0F,$9D,$8D,$28,$BD,$94,$06,$20,$1B,$0F,$09,$80,$9D,$B5,$28
	.byte $BD,$BC,$06,$20,$1B,$0F,$09,$80,$9D,$DD,$28,$CA,$10,$DE,$A2,$07
	.byte $BD,$62,$06,$9D,$83,$28,$BD,$8A,$06,$09,$80,$9D,$AB,$28,$BD,$B2
	.byte $06,$09,$80,$9D,$D3,$28,$CA,$10,$E7,$60,$C9,$01,$F0,$11,$C9,$0C
	.byte $F0,$11,$C9,$0D,$F0,$11,$C9,$00,$F0,$04,$29,$DF,$09,$40,$60,$A9
	.byte $1F,$D0,$FB,$A9,$0B,$D0,$F7,$A9,$0E,$D0,$F3,$AD,$84,$02,$F0,$FB
	.byte $AD,$85,$02,$F0,$F6,$AD,$1F,$D0,$29,$01,$F0,$EF,$60,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$A8
	.byte $A9,$00,$8D,$70,$10,$A2,$08,$9D,$00,$D2,$CA,$10,$FA,$A9,$03,$8D
	.byte $0F,$D2,$98,$29,$03,$A8,$B9,$4F,$10,$8D,$AF,$24,$B9,$4B,$10,$8D
	.byte $D4,$26,$B9,$53,$10,$8D,$B3,$24,$98,$0A,$A8,$B9,$1B,$10,$8D,$CF
	.byte $24,$B9,$1C,$10,$8D,$D7,$24,$B9,$33,$10,$8D,$0E,$25,$B9,$34,$10
	.byte $8D,$16,$25,$B9,$3B,$10,$8D,$42,$25,$B9,$3C,$10,$8D,$4A,$25,$B9
	.byte $23,$10,$8D,$71,$25,$B9,$24,$10,$8D,$79,$25,$B9,$2B,$10,$8D,$A5
	.byte $25,$B9,$2C,$10,$8D,$AD,$25,$B9,$43,$10,$8D,$36,$24,$8D,$38,$26
	.byte $B9,$44,$10,$8D,$3E,$24,$8D,$40,$26,$60,$00,$00,$61,$11,$D7,$1A
	.byte $77,$21,$00,$00,$A1,$14,$D7,$1D,$F7,$22,$00,$00,$81,$16,$17,$1F
	.byte $77,$23,$00,$00,$21,$13,$D7,$1B,$F7,$21,$00,$00,$E1,$13,$D7,$1C
	.byte $77,$22,$00,$00,$61,$18,$57,$20,$F7,$23,$00,$06,$05,$06,$00,$69
	.byte $30,$04,$00,$00,$04,$00,$62,$E4,$7F,$24,$7F,$24,$7F,$24,$00,$00
	.byte $01,$08,$14,$C0,$01,$A1,$10,$B6,$01,$2F,$0B,$25,$74,$75,$0B,$01
	.byte $06,$05,$04,$03,$02,$02,$02,$02,$02,$02,$02,$02,$01,$01,$01,$01
	.byte $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$00
	.byte $08,$0F,$0A,$06,$05,$04,$04,$03,$03,$02,$02,$01,$01,$01,$01,$00
	.byte $09,$07,$05,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04
	.byte $04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$04,$03,$03
	.byte $03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03,$03
	.byte $02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$02,$01,$01,$01,$00
	.byte $09,$08,$07,$05,$03,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01
	.byte $01,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $09,$09,$08,$07,$06,$05,$04,$04,$03,$03,$02,$02,$01,$01,$01,$01
	.byte $01,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $B6,$00,$B6,$00,$00,$00,$B6,$00,$00,$00,$B6,$00,$5C,$00,$B6,$5C
	.byte $B6,$00,$B6,$00,$00,$00,$B6,$00,$00,$00,$B6,$00,$5C,$00,$65,$00
	.byte $B6,$00,$B6,$00,$0A,$00,$B6,$00,$00,$00,$B6,$5C,$04,$00,$B6,$5C
	.byte $B6,$00,$B6,$00,$0A,$00,$B6,$00,$00,$00,$B6,$5C,$04,$00,$65,$00
	.byte $98,$00,$98,$00,$0A,$00,$98,$00,$00,$00,$98,$4D,$04,$00,$98,$4D
	.byte $98,$00,$98,$00,$0A,$00,$98,$00,$00,$00,$98,$4D,$04,$00,$44,$00
	.byte $CB,$00,$CB,$00,$0A,$00,$CB,$00,$00,$00,$CB,$65,$04,$00,$CB,$65
	.byte $CB,$00,$CB,$00,$0A,$00,$CB,$00,$00,$00,$CB,$65,$04,$00,$53,$00
	.byte $B6,$00,$B6,$B6,$0A,$00,$B6,$B6,$00,$B6,$B6,$5C,$04,$00,$B6,$5C
	.byte $B6,$00,$B6,$B6,$0A,$00,$B6,$B6,$00,$B6,$B6,$5C,$04,$00,$65,$5C
	.byte $98,$00,$98,$98,$0A,$00,$98,$98,$00,$98,$98,$4D,$04,$00,$98,$4D
	.byte $98,$00,$98,$98,$0A,$00,$98,$98,$00,$98,$98,$4D,$04,$00,$44,$4D
	.byte $CB,$00,$CB,$CB,$0A,$00,$CB,$CB,$00,$CB,$CB,$65,$04,$00,$CB,$65
	.byte $CB,$00,$CB,$CB,$0A,$00,$CB,$CB,$00,$CB,$CB,$65,$04,$00,$53,$65
	.byte $E6,$00,$E6,$00,$0A,$00,$E6,$00,$00,$00,$E6,$74,$04,$00,$E6,$74
	.byte $E6,$00,$E6,$00,$0A,$00,$E6,$00,$00,$00,$E6,$74,$04,$00,$89,$74
	.byte $F5,$00,$F5,$00,$0A,$00,$F5,$00,$00,$00,$F5,$7A,$04,$00,$F5,$7A
	.byte $F5,$00,$F5,$00,$0A,$00,$F5,$00,$00,$00,$F5,$7A,$04,$00,$A1,$7A
	.byte $B6,$00,$2D,$2D,$04,$00,$00,$2D,$B6,$00,$00,$2D,$04,$00,$04,$2D
	.byte $B6,$00,$2D,$1E,$04,$00,$00,$2D,$B6,$00,$2D,$2D,$04,$00,$08,$0C
	.byte $B6,$00,$00,$00,$0A,$00,$B6,$00,$00,$00,$B6,$00,$04,$00,$B6,$00
	.byte $B6,$00,$00,$00,$0A,$00,$B6,$00,$00,$00,$B6,$00,$04,$00,$B6,$02
	.byte $98,$00,$00,$00,$0A,$00,$98,$00,$00,$00,$98,$00,$04,$00,$98,$00
	.byte $98,$00,$00,$00,$0A,$00,$98,$00,$00,$00,$98,$00,$04,$00,$98,$02
	.byte $CB,$00,$00,$00,$0A,$00,$CB,$00,$00,$00,$CB,$00,$04,$00,$CB,$00
	.byte $CB,$00,$00,$00,$0A,$00,$CB,$00,$00,$00,$CB,$00,$04,$00,$CB,$02
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $39,$00,$00,$00,$39,$00,$00,$00,$39,$00,$00,$32,$00,$00,$39,$00
	.byte $39,$00,$00,$00,$39,$00,$00,$00,$39,$00,$00,$32,$00,$00,$40,$00
	.byte $25,$00,$00,$00,$25,$00,$00,$00,$25,$00,$00,$23,$00,$00,$25,$00
	.byte $25,$00,$00,$00,$25,$00,$00,$00,$25,$00,$00,$23,$00,$00,$2A,$00
	.byte $2A,$00,$00,$00,$2A,$00,$00,$00,$2A,$00,$00,$25,$00,$00,$2A,$00
	.byte $2A,$00,$00,$00,$2A,$00,$00,$00,$2A,$00,$00,$25,$00,$00,$2F,$00
	.byte $2F,$00,$00,$00,$2F,$00,$00,$00,$2F,$00,$00,$2A,$00,$00,$2F,$00
	.byte $2F,$00,$00,$00,$2F,$00,$00,$00,$2F,$00,$00,$2A,$00,$00,$2F,$00
	.byte $32,$00,$00,$00,$32,$00,$00,$00,$32,$00,$00,$2F,$00,$00,$32,$00
	.byte $32,$00,$00,$00,$32,$00,$00,$00,$32,$00,$00,$2F,$00,$00,$3C,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $2F,$00,$00,$00,$2F,$00,$00,$00,$2F,$00,$00,$2A,$00,$00,$2F,$00
	.byte $2F,$00,$00,$00,$2F,$00,$00,$00,$2F,$00,$00,$2A,$00,$00,$32,$00
	.byte $40,$00,$00,$00,$40,$00,$00,$00,$40,$00,$00,$39,$00,$00,$40,$00
	.byte $40,$00,$00,$00,$40,$00,$00,$00,$40,$00,$00,$39,$00,$00,$48,$00
	.byte $40,$00,$00,$00,$40,$00,$00,$00,$40,$00,$00,$40,$00,$00,$40,$00
	.byte $40,$00,$00,$00,$40,$00,$00,$00,$40,$00,$00,$40,$00,$00,$40,$00
	.byte $39,$00,$00,$00,$39,$00,$00,$00,$39,$00,$00,$32,$00,$00,$39,$00
	.byte $39,$00,$00,$00,$39,$00,$00,$00,$39,$00,$00,$32,$00,$00,$40,$00
	.byte $3C,$00,$00,$00,$3C,$00,$00,$00,$3C,$00,$00,$39,$00,$00,$3C,$00
	.byte $3C,$00,$00,$00,$3C,$00,$00,$00,$3C,$00,$00,$39,$00,$00,$4C,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $72,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $60,$00,$00,$00,$72,$00,$60,$00,$00,$00,$55,$00,$00,$00,$00,$00
	.byte $72,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $60,$00,$00,$00,$55,$00,$60,$00,$00,$00,$00,$00,$72,$00,$00,$00
	.byte $80,$00,$00,$00,$99,$00,$80,$00,$00,$00,$00,$00,$00,$00,$60,$00
	.byte $80,$00,$00,$00,$00,$00,$80,$00,$72,$00,$00,$00,$66,$00,$00,$00
	.byte $72,$00,$00,$00,$00,$00,$00,$00,$60,$00,$00,$00,$55,$00,$60,$00
	.byte $00,$00,$00,$00,$72,$00,$00,$00,$60,$00,$00,$00,$55,$00,$00,$00
	.byte $4C,$00,$00,$00,$00,$00,$00,$00,$40,$00,$00,$00,$00,$00,$39,$00
	.byte $00,$00,$00,$00,$40,$00,$00,$00,$4C,$00,$00,$60,$00,$00,$4C,$00
	.byte $55,$00,$00,$00,$00,$00,$00,$00,$4C,$00,$00,$00,$00,$00,$55,$00
	.byte $00,$00,$00,$00,$60,$00,$00,$00,$55,$00,$00,$00,$4C,$00,$00,$00
	.byte $66,$00,$00,$00,$00,$00,$00,$00,$60,$00,$00,$00,$00,$00,$66,$00
	.byte $00,$00,$00,$00,$72,$00,$00,$00,$66,$00,$00,$00,$55,$00,$00,$00
	.byte $72,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $72,$00,$72,$72,$00,$72,$72,$00,$72,$00,$72,$00,$66,$00,$72,$00
	.byte $99,$00,$99,$99,$00,$99,$99,$00,$99,$00,$99,$00,$90,$00,$99,$00
	.byte $60,$00,$60,$60,$00,$60,$60,$00,$60,$00,$60,$00,$55,$00,$60,$00
	.byte $80,$00,$80,$80,$00,$80,$80,$00,$80,$00,$80,$00,$72,$00,$80,$00
	.byte $66,$00,$66,$66,$00,$66,$66,$00,$66,$00,$66,$00,$60,$00,$66,$00
	.byte $80,$00,$80,$80,$00,$80,$80,$00,$80,$00,$80,$00,$72,$00,$80,$00
	.byte $4C,$00,$00,$4C,$72,$00,$60,$00,$00,$00,$72,$00,$60,$00,$55,$00
	.byte $4C,$00,$00,$4C,$39,$00,$4C,$00,$00,$00,$72,$00,$60,$00,$55,$00
	.byte $4C,$00,$00,$4C,$80,$00,$60,$00,$00,$00,$80,$00,$60,$00,$55,$00
	.byte $4C,$00,$00,$4C,$40,$00,$4C,$00,$00,$00,$80,$00,$60,$00,$55,$00
	.byte $55,$00,$00,$55,$80,$00,$66,$00,$00,$00,$80,$00,$66,$00,$60,$00
	.byte $55,$00,$00,$55,$40,$00,$55,$00,$00,$00,$80,$00,$66,$00,$55,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $72,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $60,$00,$00,$00,$72,$00,$60,$00,$00,$00,$55,$00,$00,$00,$00,$00
	.byte $72,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $60,$00,$00,$00,$55,$00,$60,$00,$00,$00,$00,$00,$72,$00,$00,$00
	.byte $80,$00,$00,$00,$99,$00,$80,$00,$00,$00,$00,$00,$00,$00,$60,$00
	.byte $80,$00,$00,$00,$00,$00,$80,$00,$72,$00,$00,$00,$66,$00,$00,$00
	.byte $72,$00,$00,$00,$00,$00,$00,$00,$60,$00,$00,$00,$55,$00,$60,$00
	.byte $00,$00,$00,$00,$72,$00,$00,$00,$60,$00,$00,$00,$55,$00,$00,$00
	.byte $4C,$00,$00,$00,$00,$00,$00,$00,$40,$00,$00,$00,$00,$00,$39,$00
	.byte $00,$00,$00,$00,$40,$00,$00,$00,$4C,$00,$00,$60,$00,$00,$4C,$00
	.byte $55,$00,$00,$00,$00,$00,$00,$00,$4C,$00,$00,$00,$00,$00,$55,$00
	.byte $00,$00,$00,$00,$60,$00,$00,$00,$55,$00,$00,$00,$4C,$00,$00,$00
	.byte $66,$00,$00,$00,$00,$00,$00,$00,$60,$00,$00,$00,$00,$00,$66,$00
	.byte $00,$00,$00,$00,$72,$00,$00,$00,$66,$00,$00,$00,$55,$00,$00,$00
	.byte $72,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $60,$00,$60,$60,$00,$60,$60,$00,$60,$00,$60,$00,$55,$00,$60,$00
	.byte $72,$00,$72,$72,$00,$72,$72,$00,$72,$00,$72,$00,$66,$00,$72,$00
	.byte $4C,$00,$4C,$4C,$00,$4C,$4C,$00,$4C,$00,$4C,$00,$44,$00,$4C,$00
	.byte $60,$00,$60,$60,$00,$60,$60,$00,$60,$00,$60,$00,$55,$00,$60,$00
	.byte $55,$00,$55,$55,$00,$55,$55,$00,$55,$00,$55,$00,$4C,$00,$55,$00
	.byte $66,$00,$66,$66,$00,$66,$66,$00,$66,$00,$66,$00,$60,$00,$66,$00
	.byte $4C,$00,$00,$4C,$72,$00,$60,$00,$00,$00,$72,$00,$60,$00,$55,$00
	.byte $4C,$00,$00,$4C,$39,$00,$4C,$00,$00,$00,$72,$00,$60,$00,$55,$00
	.byte $4C,$00,$00,$4C,$80,$00,$60,$00,$00,$00,$80,$00,$60,$00,$55,$00
	.byte $4C,$00,$00,$4C,$40,$00,$4C,$00,$00,$00,$80,$00,$60,$00,$55,$00
	.byte $55,$00,$00,$55,$80,$00,$66,$00,$00,$00,$80,$00,$66,$00,$60,$00
	.byte $55,$00,$00,$55,$40,$00,$55,$00,$00,$00,$80,$00,$66,$00,$55,$00
	.byte $01,$00,$00,$00,$00,$00,$01,$01,$01,$09,$09,$01,$02,$01,$01,$00
	.byte $00,$00,$02,$01,$01,$00,$00,$00,$03,$02,$02,$00,$00,$00,$02,$01
	.byte $01,$00,$00,$00,$03,$02,$02,$00,$00,$00,$04,$03,$03,$00,$00,$00
	.byte $04,$03,$03,$00,$00,$00,$02,$01,$01,$00,$00,$00,$02,$01,$01,$01
	.byte $01,$00,$02,$01,$01,$02,$02,$00,$03,$02,$02,$03,$03,$00,$02,$01
	.byte $01,$04,$04,$00,$03,$02,$02,$05,$05,$00,$04,$03,$03,$06,$06,$00
	.byte $04,$03,$03,$07,$07,$00,$02,$01,$01,$08,$08,$00,$02,$01,$01,$01
	.byte $01,$00,$02,$01,$01,$02,$02,$00,$03,$02,$02,$03,$03,$00,$02,$01
	.byte $01,$04,$04,$00,$03,$02,$02,$05,$05,$00,$04,$03,$03,$06,$06,$00
	.byte $04,$03,$03,$07,$07,$00,$05,$01,$01,$08,$08,$00,$05,$01,$01,$09
	.byte $09,$01,$05,$01,$01,$09,$09,$01,$06,$02,$02,$0A,$0A,$01,$05,$01
	.byte $01,$09,$09,$01,$06,$02,$02,$0A,$0A,$01,$07,$03,$03,$0B,$0B,$01
	.byte $07,$03,$03,$0B,$0B,$01,$05,$01,$01,$09,$09,$01,$05,$01,$01,$00
	.byte $00,$00,$05,$01,$01,$01,$01,$00,$05,$01,$01,$02,$02,$00,$06,$02
	.byte $02,$03,$03,$00,$05,$01,$01,$04,$04,$00,$06,$02,$02,$05,$05,$00
	.byte $07,$03,$03,$06,$06,$00,$07,$03,$03,$07,$07,$00,$05,$01,$01,$08
	.byte $08,$00,$05,$01,$01,$01,$01,$00,$05,$01,$01,$02,$02,$00,$06,$02
	.byte $02,$03,$03,$00,$05,$01,$01,$04,$04,$00,$06,$02,$02,$05,$05,$00
	.byte $07,$03,$03,$06,$06,$00,$07,$03,$03,$07,$07,$00,$05,$01,$01,$08
	.byte $08,$00,$05,$01,$01,$09,$09,$01,$05,$01,$01,$09,$09,$01,$06,$02
	.byte $02,$0A,$0A,$01,$05,$01,$01,$09,$09,$01,$06,$02,$02,$0A,$0A,$01
	.byte $07,$03,$03,$0B,$0B,$01,$07,$03,$03,$0B,$0B,$01,$05,$01,$01,$09
	.byte $09,$01,$02,$01,$01,$00,$00,$00,$04,$03,$03,$00,$00,$00,$08,$04
	.byte $04,$00,$00,$00,$09,$05,$05,$00,$00,$00,$0A,$00,$00,$09,$09,$01
	.byte $0A,$00,$00,$09,$09,$01,$05,$01,$01,$09,$09,$01,$05,$01,$01,$09
	.byte $09,$01,$06,$02,$02,$0A,$0A,$01,$05,$01,$01,$09,$09,$01,$06,$02
	.byte $02,$0A,$0A,$01,$07,$03,$03,$0B,$0B,$01,$07,$03,$03,$0B,$0B,$01
	.byte $05,$01,$01,$09,$09,$01,$0B,$01,$01,$0C,$0C,$01,$0B,$01,$01,$0C
	.byte $0C,$01,$0C,$02,$02,$0D,$0D,$01,$0B,$01,$01,$0C,$0C,$01,$0C,$02
	.byte $02,$0D,$0D,$01,$0D,$03,$03,$0E,$0E,$01,$0D,$03,$03,$0E,$0E,$01
	.byte $0B,$01,$01,$08,$08,$01,$05,$01,$01,$0C,$0C,$01,$05,$01,$01,$0C
	.byte $0C,$01,$06,$02,$02,$0D,$0D,$01,$05,$01,$01,$0C,$0C,$01,$06,$02
	.byte $02,$0D,$0D,$01,$07,$03,$03,$0E,$0E,$01,$07,$03,$03,$0E,$0E,$01
	.byte $05,$01,$01,$08,$08,$01,$06,$02,$02,$0A,$0A,$01,$06,$02,$02,$0A
	.byte $0A,$01,$05,$01,$01,$09,$09,$01,$05,$01,$01,$09,$09,$01,$06,$02
	.byte $02,$0A,$0A,$01,$06,$02,$02,$0A,$0A,$01,$05,$01,$01,$09,$09,$01
	.byte $05,$01,$01,$09,$09,$01,$06,$02,$02,$0A,$0A,$01,$07,$03,$03,$0B
	.byte $0B,$01,$05,$01,$01,$09,$09,$01,$05,$01,$01,$09,$09,$01,$01,$01
	.byte $01,$09,$09,$01,$00,$01,$01,$09,$09,$01,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$B6,$00,$B6,$00,$03,$00,$5C,$00,$B6,$00
	.byte $B6,$00,$03,$00,$5C,$B6,$B6,$00,$B6,$00,$03,$00,$5C,$00,$CB,$00
	.byte $CB,$00,$03,$00,$65,$CB,$B6,$00,$B6,$00,$03,$00,$5C,$00,$B6,$00
	.byte $B6,$00,$03,$00,$5C,$B6,$E6,$00,$E6,$00,$03,$00,$74,$00,$E6,$00
	.byte $E6,$00,$03,$00,$74,$E6,$F5,$00,$F5,$00,$03,$00,$7A,$00,$F5,$00
	.byte $F5,$00,$03,$00,$7A,$F5,$E6,$00,$E6,$00,$03,$00,$74,$00,$CB,$00
	.byte $CB,$00,$03,$00,$65,$CB,$B6,$00,$B6,$00,$03,$00,$5C,$00,$B6,$00
	.byte $B6,$00,$03,$00,$5C,$B6,$E6,$00,$E6,$00,$03,$00,$74,$00,$E6,$00
	.byte $E6,$00,$03,$00,$74,$E6,$98,$00,$98,$00,$03,$00,$4D,$00,$98,$00
	.byte $98,$00,$03,$00,$4D,$98,$CB,$00,$CB,$00,$03,$00,$65,$00,$CB,$00
	.byte $CB,$00,$03,$00,$74,$E6,$F5,$00,$F5,$00,$03,$00,$7A,$00,$F5,$00
	.byte $F5,$00,$03,$00,$7A,$F5,$B6,$00,$B6,$00,$03,$00,$5C,$00,$A1,$00
	.byte $A1,$00,$03,$00,$53,$A1,$F5,$00,$F5,$00,$03,$00,$7A,$00,$F5,$00
	.byte $F5,$00,$03,$00,$7A,$F5,$B6,$00,$B6,$00,$03,$00,$5C,$00,$B6,$00
	.byte $B6,$00,$03,$00,$5C,$B6,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$25,$00,$00,$00,$00,$00,$25,$00,$00,$00
	.byte $00,$00,$25,$00,$00,$00,$25,$00,$00,$00,$25,$00,$2A,$00,$00,$00
	.byte $00,$00,$2A,$00,$00,$00,$2F,$00,$00,$00,$00,$00,$2F,$00,$00,$00
	.byte $00,$00,$2F,$00,$00,$00,$2F,$00,$00,$00,$00,$00,$2F,$00,$00,$00
	.byte $00,$00,$2F,$00,$00,$00,$32,$00,$00,$00,$00,$00,$32,$00,$00,$00
	.byte $00,$00,$32,$00,$00,$00,$2F,$00,$00,$00,$00,$00,$32,$00,$00,$00
	.byte $00,$00,$32,$00,$00,$00,$2F,$00,$00,$00,$00,$00,$2F,$00,$00,$00
	.byte $00,$00,$2F,$00,$00,$00,$2F,$00,$00,$00,$2F,$00,$2F,$00,$00,$00
	.byte $00,$00,$2F,$00,$00,$00,$2F,$00,$00,$00,$00,$00,$2F,$00,$00,$00
	.byte $00,$00,$2F,$00,$00,$00,$32,$00,$00,$00,$00,$00,$32,$00,$00,$00
	.byte $00,$00,$32,$00,$00,$00,$3C,$00,$00,$00,$00,$00,$3C,$00,$00,$00
	.byte $00,$00,$3C,$00,$00,$00,$2F,$00,$00,$00,$00,$00,$2F,$00,$00,$00
	.byte $00,$00,$2F,$00,$00,$00,$3C,$00,$00,$00,$00,$00,$3C,$00,$00,$00
	.byte $00,$00,$3C,$00,$00,$00,$2F,$00,$00,$00,$00,$00,$2F,$00,$00,$00
	.byte $00,$00,$2F,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$39,$00,$00,$00,$00,$00,$39,$00,$00,$00
	.byte $00,$00,$39,$00,$00,$00,$39,$00,$00,$00,$39,$00,$40,$00,$00,$00
	.byte $00,$00,$40,$00,$00,$00,$25,$00,$00,$00,$00,$00,$25,$00,$00,$00
	.byte $00,$00,$25,$00,$00,$00,$23,$00,$00,$00,$00,$00,$23,$00,$00,$00
	.byte $00,$00,$23,$00,$00,$00,$25,$00,$00,$00,$00,$00,$25,$00,$00,$00
	.byte $00,$00,$25,$00,$00,$00,$23,$00,$00,$00,$00,$00,$25,$00,$00,$00
	.byte $00,$00,$25,$00,$00,$00,$39,$00,$00,$00,$00,$00,$39,$00,$00,$00
	.byte $00,$00,$39,$00,$00,$00,$48,$00,$00,$00,$48,$00,$48,$00,$00,$00
	.byte $00,$00,$48,$00,$00,$00,$25,$00,$00,$00,$00,$00,$25,$00,$00,$00
	.byte $00,$00,$25,$00,$00,$00,$2A,$00,$00,$00,$00,$00,$2A,$00,$00,$00
	.byte $00,$00,$2A,$00,$00,$00,$2A,$00,$00,$00,$00,$00,$2A,$00,$00,$00
	.byte $00,$00,$2A,$00,$00,$00,$25,$00,$00,$00,$00,$00,$25,$00,$00,$00
	.byte $00,$00,$23,$00,$00,$00,$2A,$00,$00,$00,$00,$00,$2A,$00,$00,$00
	.byte $00,$00,$2A,$00,$00,$00,$25,$00,$00,$00,$00,$00,$25,$00,$00,$00
	.byte $00,$00,$25,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$72,$00,$72,$00,$72,$00,$72,$00,$72,$00
	.byte $72,$00,$72,$00,$48,$00,$72,$00,$72,$00,$72,$00,$80,$00,$80,$00
	.byte $80,$00,$80,$00,$80,$00,$99,$00,$C1,$00,$00,$00,$E6,$00,$00,$00
	.byte $99,$00,$90,$00,$AD,$00,$99,$00,$C1,$00,$00,$00,$E6,$00,$00,$00
	.byte $99,$00,$AD,$00,$C1,$00,$AD,$00,$CC,$00,$00,$00,$F3,$00,$00,$00
	.byte $AD,$00,$99,$00,$90,$00,$90,$00,$00,$00,$CC,$00,$99,$00,$00,$00
	.byte $CC,$00,$C1,$00,$AD,$00,$99,$00,$C1,$00,$E6,$00,$74,$00,$00,$00
	.byte $99,$00,$90,$00,$AD,$00,$99,$00,$C1,$00,$E6,$00,$74,$00,$00,$00
	.byte $99,$00,$AD,$00,$C1,$00,$AD,$00,$CC,$00,$F3,$00,$79,$00,$00,$00
	.byte $AD,$00,$99,$00,$90,$00,$90,$00,$00,$00,$CC,$00,$99,$00,$00,$00
	.byte $CC,$00,$AD,$00,$CC,$00,$72,$00,$72,$00,$72,$00,$72,$00,$72,$00
	.byte $72,$00,$72,$00,$48,$00,$72,$00,$72,$00,$72,$00,$72,$00,$72,$00
	.byte $72,$00,$72,$00,$72,$00,$40,$00,$4C,$00,$00,$00,$60,$00,$00,$00
	.byte $40,$00,$48,$00,$4C,$00,$55,$00,$00,$00,$00,$00,$00,$00,$80,$00
	.byte $00,$00,$90,$00,$00,$00,$99,$00,$00,$00,$79,$00,$4C,$00,$00,$00
	.byte $00,$00,$66,$00,$00,$00,$60,$00,$00,$00,$00,$00,$48,$00,$55,$00
	.byte $00,$00,$00,$00,$00,$00,$99,$00,$79,$00,$66,$00,$4C,$00,$00,$00
	.byte $66,$00,$00,$00,$4C,$00,$72,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$4C,$00,$72,$00,$72,$00,$4C,$00,$72,$00
	.byte $72,$00,$4C,$00,$48,$00,$4C,$00,$72,$00,$72,$00,$55,$00,$80,$00
	.byte $80,$00,$55,$00,$80,$00,$99,$00,$C1,$00,$00,$00,$E6,$00,$00,$00
	.byte $99,$00,$90,$00,$AD,$00,$99,$00,$C1,$00,$00,$00,$E6,$00,$00,$00
	.byte $99,$00,$AD,$00,$C1,$00,$AD,$00,$CC,$00,$00,$00,$F3,$00,$00,$00
	.byte $AD,$00,$99,$00,$90,$00,$90,$00,$00,$00,$CC,$00,$99,$00,$00,$00
	.byte $CC,$00,$C1,$00,$AD,$00,$99,$00,$C1,$00,$E6,$00,$74,$00,$00,$00
	.byte $99,$00,$90,$00,$AD,$00,$99,$00,$C1,$00,$E6,$00,$74,$00,$00,$00
	.byte $99,$00,$AD,$00,$C1,$00,$AD,$00,$CC,$00,$F3,$00,$79,$00,$00,$00
	.byte $AD,$00,$99,$00,$90,$00,$90,$00,$00,$00,$CC,$00,$99,$00,$00,$00
	.byte $CC,$00,$AD,$00,$CC,$00,$4C,$00,$72,$00,$72,$00,$4C,$00,$72,$00
	.byte $72,$00,$4C,$00,$48,$00,$48,$00,$72,$00,$72,$00,$48,$00,$72,$00
	.byte $72,$00,$48,$00,$72,$00,$40,$00,$4C,$00,$00,$00,$60,$00,$00,$00
	.byte $40,$00,$48,$00,$4C,$00,$55,$00,$00,$00,$00,$00,$00,$00,$80,$00
	.byte $00,$00,$90,$00,$00,$00,$99,$00,$00,$00,$79,$00,$4C,$00,$00,$00
	.byte $00,$00,$66,$00,$00,$00,$60,$00,$00,$00,$00,$00,$48,$00,$55,$00
	.byte $00,$00,$00,$00,$00,$00,$99,$00,$79,$00,$66,$00,$4C,$00,$00,$00
	.byte $66,$00,$00,$00,$4C,$00,$72,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$01,$01,$00,$01,$01,$01
	.byte $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$02,$02
	.byte $02,$02,$02,$00,$03,$03,$03,$03,$03,$00,$02,$02,$02,$02,$02,$00
	.byte $03,$03,$03,$03,$03,$00,$02,$02,$02,$04,$04,$00,$03,$03,$03,$05
	.byte $05,$00,$02,$02,$02,$04,$04,$00,$03,$03,$03,$05,$05,$00,$04,$04
	.byte $04,$06,$06,$01,$04,$04,$04,$06,$06,$01,$04,$04,$04,$06,$06,$01
	.byte $04,$04,$04,$06,$06,$01,$02,$02,$02,$02,$02,$00,$03,$03,$03,$03
	.byte $03,$00,$02,$02,$02,$02,$02,$02,$03,$03,$03,$03,$03,$02,$02,$02
	.byte $02,$04,$04,$00,$03,$03,$03,$05,$05,$00,$02,$02,$02,$04,$04,$02
	.byte $03,$03,$03,$05,$05,$02,$05,$05,$05,$07,$07,$00,$06,$06,$06,$08
	.byte $08,$00,$05,$05,$05,$07,$07,$00,$07,$07,$07,$09,$09,$00,$05,$05
	.byte $05,$07,$07,$02,$06,$06,$06,$08,$08,$02,$05,$05,$05,$07,$07,$02
	.byte $07,$07,$07,$09,$09,$02,$02,$02,$02,$02,$02,$02,$03,$03,$03,$03
	.byte $03,$02,$02,$02,$02,$02,$02,$02,$03,$03,$03,$03,$03,$02,$02,$02
	.byte $02,$04,$04,$02,$03,$03,$03,$05,$05,$02,$02,$02,$02,$04,$04,$02
	.byte $03,$03,$03,$05,$05,$02,$05,$05,$05,$07,$07,$02,$06,$06,$06,$08
	.byte $08,$02,$05,$05,$05,$07,$07,$02,$07,$07,$07,$09,$09,$02,$05,$05
	.byte $05,$07,$07,$00,$06,$06,$06,$08,$08,$00,$05,$05,$05,$07,$07,$00
	.byte $07,$07,$07,$09,$09,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$98,$00,$98,$4D,$30,$98,$4D,$98,$00,$98
	.byte $98,$4D,$03,$00,$56,$4D,$98,$00,$98,$4D,$30,$98,$4D,$98,$00,$98
	.byte $98,$4D,$03,$00,$56,$4D,$C5,$00,$C5,$62,$30,$C5,$62,$C5,$00,$C5
	.byte $C5,$62,$03,$00,$65,$62,$C5,$00,$C5,$62,$30,$C5,$62,$C5,$00,$C5
	.byte $C5,$62,$03,$00,$65,$62,$CB,$00,$CB,$65,$30,$CB,$65,$CB,$00,$CB
	.byte $CB,$65,$03,$00,$74,$65,$CB,$00,$CB,$65,$30,$CB,$65,$CB,$00,$CB
	.byte $CB,$65,$03,$00,$74,$65,$00,$00,$00,$00,$00,$00,$00,$00,$00

; End of cartridge image.


; ---- segment 35: $BC00-$BF2C (813 bytes) ----
; FONT / TEXT / TABLES + RUNAD TRAMPOLINE.
;
; This segment OVERWRITES the boot-time credit screen at $BC00..
; ($BC00..$BC69 was the DL + 2 rows of mode-2 text from segment 0;
; now those bytes become font/text/data).  Layout:
;
;   $BC00..$BCFF  page-0 worth of tables & text strings to be
;                 relocated to $0700.  Visible decoded text
;                 includes things like "JANASSOFT" (Polish coder
;                 alias), title-screen labels (the leading sequence
;                 $10 $10 $10 $10 $XX $10 $10 patterns are "menu
;                 row" templates).
;   $BD00..$BDFF  page-1 worth of similar data — relocated to $0800
;                 (recall $BD00 was previously the bank-swap stub,
;                 but that stub is no longer needed and its memory
;                 is reclaimed for content data).
;   $BE00..$BEFF  page-2 of relocated data → $0900.  Contains font
;                 glyph bitmaps: the byte sequences
;                 $7C $FE $C6 $FE $C6 $C6 $44 etc. are 8-byte
;                 glyph cells for characters '0'..'9', 'A'..'Z' —
;                 a custom oversized font.
;   $BF00..$BF2C  RUNAD trampoline code (see below).
;
; The bytes near the END of the segment (offset 768.. inside the
; data block) decode as:
;
;   $BF00  LDX #$00              ; 30-byte boot relocator
;   $BF02  LDA $BC00,X
;   $BF05  STA $0700,X
;   $BF08  LDA $BD00,X
;   $BF0B  STA $0800,X
;   $BF0E  LDA $BE00,X
;   $BF11  STA $0900,X
;   $BF14  INX
;   $BF15  BNE $BF02             ; copy three pages: $BC00→$0700,
;                                 ;                  $BD00→$0800,
;                                 ;                  $BE00→$0900
;   $BF17  STX $0244             ; ATRACT := 0 (X is 0 here)
;   $BF1A  LDA #$64
;   $BF1C  STA $02 / $0A / $0C   ; CASINI/DOSVEC/DOSINI lo := $64
;   $BF22  LDA #$84
;   $BF24  STA $03 / $0B / $0D   ; CASINI/DOSVEC/DOSINI hi := $84
;   $BF2A  JMP $8464             ; → main program entry
;
; $8464 lives inside the decompressed STAGE-7 image ($8000..$9FFF).
; It's the demo's actual entry point.  By seeding the three init
; vectors with the same address, the program can survive a SYSTEM
; RESET (warm-boot would JMP through DOSINI) and re-enter itself.
;
; Segment 36 below writes RUNAD ($02E0/$02E1) := $BF00, so DOS
; jumps here once the file is fully loaded.
	org $BC00

s35_L_BC00
	brk
	.byte $00,$10,$10,$10,$10,$16,$10,$10,$00,$00,$00,$2A,$21,$2E,$21,$33
	.byte $33,$2F,$26,$34,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$10,$10,$10,$10,$15,$10,$10
	.byte $00,$00,$00,$22,$32,$21,$39,$21,$2E,$00,$23,$28,$29,$30,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$10,$10,$10,$10,$14,$10,$10,$00,$00,$00,$28,$2F,$2D,$25,$33
	.byte $2F,$26,$34,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$10,$10,$10,$10,$13,$10,$10
	.byte $00,$00,$00,$3A,$25,$2E,$2F,$2E,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$10,$10,$10,$10,$12,$10,$10,$00,$00,$00,$3A,$35,$32,$0D,$33
	.byte $2F,$26,$34,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$10,$10,$10,$10,$11,$10,$10
	.byte $00,$00,$00,$31,$35,$21,$32,$34,$25,$34,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$1E,$00,$00,$30,$2C
	.byte $21,$39,$25,$32,$00,$12,$00,$00,$1C,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$1E,$00,$00,$30,$2C,$21,$39,$25,$32,$00,$11,$00,$00
	.byte $1C,$00,$00,$00,$00,$00,$00,$1E,$00,$00,$30,$2C,$21,$39,$25,$32
	.byte $00,$12,$00,$00,$1C,$00,$00,$00,$00,$00,$00,$1E,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$1C,$00,$00,$00,$04,$04,$04,$04
	.byte $3E,$3E,$7C,$7C,$EA,$EA,$0A,$0A,$98,$98,$28,$28,$B6,$B6,$36,$36
	.byte $F4,$F4,$54,$54,$16,$18,$1A,$1C,$1E,$1C,$1A,$18,$16,$14,$12,$12
	.byte $12,$12,$12,$12,$12,$12,$14,$16,$18,$1A,$1C,$1E,$1C,$1A,$18,$16
	.byte $00,$00,$21,$22,$23,$24,$25,$26,$27,$28,$29,$2A,$2B,$2C,$2D,$2E
	.byte $2F,$30,$31,$32,$33,$34,$35,$36,$37,$38,$39,$3A,$0D,$01,$0E,$5E
	.byte $DB,$00,$01,$00,$00,$00,$90,$00,$00,$80,$00,$00,$70,$00,$00,$60
	.byte $00,$00,$50,$00,$00,$42,$00,$00,$42,$00,$00,$40,$00,$00,$30,$87
	.byte $7F,$77,$6F,$87,$7F,$77,$6F,$00,$00,$77,$77,$55,$55,$77,$77,$77
	.byte $00,$00,$77,$77,$55,$55,$77,$77,$77,$00,$00,$47,$47,$51,$57,$74
	.byte $77,$17,$00,$00,$70,$70,$50,$50,$70,$70,$70,$00,$00,$00,$0F,$0F
	.byte $00,$01,$00,$4B,$6F,$6C,$6F,$72,$20,$6E,$61,$70,$69,$73,$75,$00
	.byte $04,$06,$08,$0A,$08,$06,$04,$00,$59,$06,$38,$81,$06,$48,$A9,$06
	.byte $58,$D1,$06,$68,$F9,$06,$78,$21,$07,$88,$49,$07,$98,$71,$07,$A8
	.byte $99,$07,$B8,$C1,$07,$C8,$00,$00,$00,$00,$00,$00,$00,$00,$7C,$FE
	.byte $C6,$FE,$C6,$C6,$44,$00,$7C,$FE,$C6,$FC,$C6,$FE,$7C,$00,$7C,$FE
	.byte $C6,$C0,$C6,$FE,$7C,$00,$7C,$FE,$66,$66,$66,$FE,$7C,$00,$7C,$FE
	.byte $C0,$F8,$C0,$FE,$7C,$00,$7C,$FE,$C0,$F8,$C0,$C0,$40,$00,$7C,$FE
	.byte $C0,$DC,$CE,$FE,$7C,$00,$44,$C6,$C6,$FE,$C6,$C6,$44,$00,$7C,$FE
	.byte $10,$10,$10,$FE,$7C,$00,$7C,$FE,$18,$18,$D8,$F8,$70,$00,$44,$C6
	.byte $CE,$FC,$CE,$C6,$44,$00,$40,$C0,$C0,$C0,$C0,$FE,$7C,$00,$44,$EE
	.byte $FE,$D6,$C6,$C6,$44,$00,$44,$E6,$F6,$DE,$CE,$C6,$44,$00,$7C,$FE
	.byte $C6,$C6,$C6,$FE,$7C,$00,$7C,$FE,$C6,$FE,$FC,$C0,$40,$00,$7C,$FE
	.byte $C6,$C6,$CE,$FE,$7F,$00,$7C,$FE,$C6,$FE,$FC,$CE,$46,$00,$7C,$FE
	.byte $C0,$7C,$06,$FE,$7C,$00,$7C,$FE,$18,$18,$18,$18,$10,$00,$44,$C6
	.byte $C6,$C6,$C6,$FE,$7C,$00,$44,$C6,$C6,$C6,$6C,$7C,$10,$00,$44,$C6
	.byte $C6,$D6,$FE,$EE,$44,$00,$44,$C6,$C6,$7C,$C6,$C6,$44,$00,$44,$C6
	.byte $C6,$7C,$18,$18,$10,$00,$7C,$FE,$18,$30,$60,$FE,$7C,$00,$00,$A2
	.byte $00,$BD,$00,$BC,$9D,$00,$07,$BD,$00,$BD,$9D,$00,$08,$BD,$00,$BE
	.byte $9D,$00,$09,$E8,$D0,$EB,$8E,$44,$02,$A9,$64,$85,$02,$85,$0A,$85
	.byte $0C,$A9,$84,$85,$03,$85,$0B,$85,$0D,$4C,$64,$84

; End of cartridge image.


; ---- segment 36: $02E0-$02E1 (2 bytes) ----
; FINAL: RUNAD := $BF00.  The very last 2 bytes of the XEX.  After
; this segment finishes loading there are no more segments, so DOS
; concludes the load by JMP'ing through RUNAD → into segment 35's
; trampoline at $BF00, which copies the relocatable tables down to
; $0700..$09FF and jumps to the demo's main entry $8464.
;
; From here the demo takes over the machine — display list, DLI,
; sound, P/M graphics, animation.  The depacker + bank-swap +
; intro-screen code has all been overwritten and is gone for good.
	org $02E0
	.word $BF00 ; RUNAD

