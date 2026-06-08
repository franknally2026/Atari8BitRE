; River Raid (Activision) — disassembled by disasm.py
; Round-trip target: byte-identical reassembly with mads.

	opt h-o+f+

	org $A000

L_A000
	lda #$00
	sta $D40E
	sta $D20E
	sta $D01D
	sta $D400
	tay
	sta $D303
L_A012
	sta $D000,y
	sta $D400,y
	sta $D200,y
	sta $D300,y
	iny
	bne L_A012
	ldx #$38
	stx $D302
	sta $D300
	ldx #$3C
	stx $D302
	ldx #$03
	stx $D20F
	ldy #$0F
L_A035
	sty $A0
	jsr L_B298
	cmp a:$0090,y
	beq L_A043
	ldy #$00
	beq L_A048
L_A043
	dey
	bpl L_A035
	ldy #$A0
L_A048
	lda #$00
	sta $00
	sta $01
L_A04E
	sta ($00),y
	iny
	bne L_A04E
	inc $01
	ldx $01
	cpx #$40
	bcc L_A04E
	ldx #$03
L_A05D
	lda L_B776,x
	sta $3F00,x
	dex
	bpl L_A05D
	ldy #$0E
	ldx #$2E
	lda $D014
	and #$0E
	sta $BF
	bne L_A077
	ldy #$1D
	ldx #$2F
L_A077
	stx $CB
	ldx #$0E
L_A07B
	lda L_B77A,y
	sta $3FA9,x
	dey
	dex
	bpl L_A07B
	lda #$0E
	ldx #$A3
L_A089
	sta $3F05,x
	dex
	bne L_A089
	stx $A8
	sta $A7
	lda #$4E
	sta $3F06
	sta $3F57
	stx $3F04
	stx $3F58
	ldx #$30
	stx $3F07
	ldx #$20
	stx $3F05
	stx $3F08
	ldx #$30
	stx $3F59
	ldy #$02
	sty $A5
	ldy #$53
	sty $A6
	lda #$00
	sta $D402
	lda #$3F
	sta $D403
	lda #$00
	sta $0200
	lda #$B5
	sta $0201
	ldx #$B2
	stx $0223
	ldy #$A5
	sty $0222
	lda #$85
	sta $0216
	lda #$B4
	sta $0217
	lda #$08
	sta $D407
	lda #$B9
	sta $01
	lda #$B7
	sta $03
	ldx #$3B
L_A0F2
	lda L_BB70,x
	sta $1000,x
	dex
	bpl L_A0F2
	ldx #$08
L_A0FD
	lda $E000,x
	sta $0800,x
	lda $E100,x
	sta $0900,x
	sta $0600,x
	lda $E300,x
	sta $0700,x
	inx
	bne L_A0FD
	inx
	stx $D00C
	ldx #$3F
L_A11B
	lda L_BEEE,x
	sta $06C0,x
	dex
	bpl L_A11B
	ldx #$6F
L_A126
	lda L_BF2E,x
	sta $0818,x
	dex
	bpl L_A126
	ldx #$17
L_A131
	lda L_BF9E,x
	sta $08D0,x
	dex
	bpl L_A131
	ldx #$2F
L_A13C
	lda L_BFB6,x
	sta $07D0,x
	dex
	bpl L_A13C
	lda #$9B
	sta $A1
	lda #$A1
	sta $A2
	ldy #$00
	lda #$FF
	ldx $6000
	cpx #$47
	beq L_A15A
	sta ($A1),y
L_A15A
	cli
	ldx #$09
L_A15D
	lda #$00
L_A15F
	sta $00,x
	inx
	bpl L_A15F
	ldx #$29
	jsr L_B0F1
	jsr L_AF80
	ldy $28
	bne L_A17E
	inc $28
	lda #$01
	sta $2A
	lda #$FF
	sta $76
	ldx #$40
	bne L_A18D
L_A17E
	bit $29
	bmi L_A18B
	jsr L_AF5B
	jsr L_B05C
	jsr L_B07C
L_A18B
	ldx #$C0
L_A18D
	lda $D40B
	cmp #$78
	bne L_A18D
	stx $D40E
L_A197
	lda $D40B
	cmp #$50
	bcc L_A197
	ldx $D300
	inx
	bne L_A1BF
	lda $D010
	beq L_A1BF
	lda $D011
	beq L_A1BF
	lda #$08
	sta $D01F
	lda $D01F
	lsr
	bcc L_A1BF
	lsr
	bcc L_A1BF
	lsr
	bcs L_A1C5
L_A1BF
	ldy #$00
	sty $78
	sty $24
L_A1C5
	lda $D20F
	and #$04
	bne L_A1CE
	sta $78
L_A1CE
	ldx $24
	bne L_A1DC
	tax
	bne L_A1F5
	lda #$03
	sta $24
L_A1D9
	jmp L_AE99
L_A1DC
	cpx #$02
	bcc L_A1F0
	beq L_A1E9
	tax
	beq L_A1D9
	dec $24
	bne L_A1D9
L_A1E9
	tax
	bne L_A1D9
	dec $24
	bne L_A1F5
L_A1F0
	tax
	beq L_A1F5
	dec $24
L_A1F5
	lda $78
	bmi L_A1D9
	lda $18
	eor $33
	sta $B1
	lda $18
	and #$0F
	bne L_A21B
	lda $D20A
	and #$0F
	cmp #$0B
	bcc L_A210
	sbc #$05
L_A210
	tax
	cpx $4E
	beq L_A21B
	lda $42,x
	ora #$40
	sta $42,x
L_A21B
	lda #$0F
	ldx $38
	cpx #$08
	bcs L_A229
	cpx #$04
	bcc L_A229
	lda #$03
L_A229
	and $18
	bne L_A26C
	lda $50
	bpl L_A261
	bit $29
	bmi L_A239
	lda $76
	bne L_A261
L_A239
	bit $41
	bpl L_A24F
	lda $3A
	cmp #$1A
	bcc L_A261
	bit $50
	bpl L_A261
	bit $20
	bmi L_A253
	inc $50
	bpl L_A261
L_A24F
	lda $2E
	bne L_A261
L_A253
	lda $38
	and #$7F
	cmp #$06
	bcs L_A25F
	inc $39
	bcc L_A261
L_A25F
	dec $39
L_A261
	lda #$03
	ldx $38
	bmi L_A26A
	lda L_BAAF,x
L_A26A
	sta $38
L_A26C
	ldx $4D
	jmp L_A2EE
L_A271
	ldy $0500,x
	cpy #$0E
	bcs L_A2ED
	cpy #$0C
	bcs L_A28F
	lda #$01
	cpy #$07
	bcs L_A284
	lda #$07
L_A284
	and $18
	bne L_A28F
	lda L_BB24,y
	sta $0500,x
	tay
L_A28F
	bit $29
	bmi L_A297
	lda $76
	bne L_A2ED
L_A297
	lda $60
	lsr
	beq L_A2ED
	cpy #$07
	beq L_A2CA
	bcc L_A2ED
	cpy #$0C
	bne L_A2AC
	lda $18
	and #$02
	bne L_A2ED
L_A2AC
	txa
	eor $B1
	ror
	bcs L_A2ED
	lda $42,x
	rol
	bpl L_A2ED
	ror
	ror
	bcc L_A2C5
	rol
	bit L_B964
	bne L_A2CA
	eor #$18
	bne L_A2C8
L_A2C5
	rol
	and #$EF
L_A2C8
	sta $42,x
L_A2CA
	lda $42,x
	and #$08
	bne L_A2DE
	lda $0516,x
	clc
	adc #$01
	cmp #$D5
	bcc L_A2EA
	lda #$2C
	bne L_A2EA
L_A2DE
	lda $0516,x
	sec
	sbc #$01
	cmp #$2C
	bcs L_A2EA
	lda #$D4
L_A2EA
	sta $0516,x
L_A2ED
	inx
L_A2EE
	cpx #$0B
	bcs L_A2F5
	jmp L_A271
L_A2F5
	ldx $2A
	beq L_A312
	lda $18
	and #$07
	bne L_A312
	dex
	bne L_A310
	dex
	lda $29
	bmi L_A310
	ora #$80
	sta $29
	stx $2A
	jmp L_A688
L_A310
	stx $2A
L_A312
	lda $19
	asl
	asl
	asl
	asl
	sta $B9
	lda $D300
	ldx $77
	beq L_A325
	lsr
	lsr
	lsr
	lsr
L_A325
	and #$0F
	sta $19
	cmp #$0F
	bne L_A332
	lda $D010,x
	bne L_A33F
L_A332
	lda $76
	sec
	sbc #$2F
	bne L_A33F
	sta $76
	ldx #$40
	stx $59
L_A33F
	ldx $76
	bmi L_A35C
	bne L_A348
	jmp L_A3E9
L_A348
	cpx #$30
	bcc L_A3B9
	bne L_A358
	ldy #$80
	sty $052C
	ldy $6A
	dey
	sty $6A
L_A358
	dec $76
	bne L_A3B9
L_A35C
	inx
	beq L_A3B9
	txa
	and #$07
	bne L_A36A
	ldy $5E
	beq L_A36A
	dec $5E
L_A36A
	dec $76
	bmi L_A3B9
	lda $75
	beq L_A375
	jsr L_B247
L_A375
	lda #$01
	sta $79
	lda $6A
	bne L_A3BC
	lda #$63
	jsr L_B261
	lda #$6E
	jsr L_B261
	lda $09
	lsr
	bcs L_A392
	jsr L_B06E
	jmp L_A3B1
L_A392
	lda $77
	beq L_A399
	jsr L_B247
L_A399
	ldx #$03
L_A39B
	lda L_BB8F,x
	eor #$C0
	sta $1033,x
	dex
	bpl L_A39B
	lda #$50
	sta $B1
	ldx #$6C
	ldy #$37
	jsr L_B064
L_A3B1
	jsr L_B21A
	lda #$20
	sta $3FB3
L_A3B9
	jmp L_A3E6
L_A3BC
	ldx #$12
	jsr L_B0F1
L_A3C1
	lda $D40B
	cmp #$50
	bcc L_A3C1
	lda $66
	sta $AA
	lda $67
	sta $AB
	lda $68
	sta $AC
	lda $69
	sta $52
	clc
	adc #$26
	adc $54
	sta $57
	bit $29
	bpl L_A3E6
	jsr L_B21A
L_A3E6
	jmp L_A5B7
L_A3E9
	ldx $1D
	bmi L_A424
	lda $0500,x
	cmp #$07
	bcc L_A424
	cmp #$0E
	bcc L_A3FC
	bne L_A40A
	inc $2E
L_A3FC
	ldy #$1F
	lda #$01
	jsr L_B1C0
	ldx $1D
	lda #$03
	jmp L_A4E0
L_A40A
	lda $5B
	adc #$01
	ldx #$04
	bcc L_A418
	lda #$FF
	sta $5C
	ldx #$03
L_A418
	sta $5B
	cpx $7A
	beq L_A424
	stx $7A
	lda #$08
	sta $7B
L_A424
	ldx $1E
	bmi L_A42E
	ldx $50
	cpx #$11
	bcs L_A436
L_A42E
	ldx $21
	bpl L_A436
	ldx $1B
	bmi L_A43F
L_A436
	ldy #$1F
	lda #$01
L_A43A
	jsr L_B1C0
	bne L_A3E6
L_A43F
	lda $5C
	sec
	sbc #$20
	bcs L_A453
	ldy $5B
	bne L_A451
	lda #$02
	ldy #$23
	jmp L_A43A
L_A451
	dec $5B
L_A453
	sta $5C
	ldx #$09
	lda $19
	tay
	and #$0C
	eor #$0C
	bne L_A466
	sta $2B
	sta $58
	beq L_A495
L_A466
	lda $2B
	clc
	adc #$08
	bcs L_A46F
	sta $2B
L_A46F
	dex
	tya
	and #$08
	beq L_A483
	dex
	bcs L_A47F
	lda $58
	sec
	sbc $2B
	bcs L_A493
L_A47F
	dec $57
	bne L_A493
L_A483
	bcs L_A491
	lda $58
	bit $B9
	bpl L_A48D
	lda #$FF
L_A48D
	adc $2B
	bcc L_A493
L_A491
	inc $57
L_A493
	sta $58
L_A495
	stx $5E
	ldx $59
	tya
	lsr
	bcs L_A4A4
L_A49D
	txa
	adc #$02
	bcc L_A4B4
	bcs L_A4B6
L_A4A4
	lsr
	bcc L_A4AD
	txa
	asl
	bcc L_A49D
	beq L_A4B6
L_A4AD
	txa
	cmp #$41
	bcc L_A4B6
	sbc #$02
L_A4B4
	sta $59
L_A4B6
	ldx $1C
	bmi L_A4C1
	ldy $0500,x
	cpy #$07
	bcs L_A4DE
L_A4C1
	ldx $1F
	bmi L_A4DB
	ldy $50
	cpy #$11
	bcc L_A4DB
	ldy $0500,x
	cpy #$08
	bcc L_A4DB
	lda #$02
	sta $0500,x
	lda #$17
	sta $7C
L_A4DB
	jmp L_A58D
L_A4DE
	lda #$02
L_A4E0
	sta $0500,x
	ldy $050B,x
	lda #$17
	sta $7C
	cpy #$0E
	bne L_A547
	sta $31
	lda $62
	sed
	adc #$00
	sta $62
	lda $61
	adc #$00
	cld
	sta $61
	inc $2E
	lda $0516,x
	sec
	sbc #$08
	cmp $39
	bcs L_A521
	lda $0516,x
	adc #$1F
	cmp $39
	bcc L_A521
	lda $38
	ora #$80
	sta $38
	lda #$37
	sta $7C
	ldy #$10
	bne L_A547
L_A521
	lda $61
	bne L_A52B
	lda $62
	cmp #$05
	bcc L_A547
L_A52B
	lda $38
	cmp #$06
	bcs L_A53C
	lda $0516,x
	sec
	sbc $39
	cmp #$29
	jmp L_A543
L_A53C
	lda $39
	sbc $0516,x
	cmp #$41
L_A543
	bcs L_A547
	inc $50
L_A547
	sed
	lda $64
	and #$F0
	sta $B1
	lda L_BB0B,y
	clc
	adc $65
	sta $65
	lda $64
	adc #$00
	sta $64
	lda $63
	adc #$00
	sta $63
	cld
	bcc L_A574
	lda #$99
	sta $63
	sta $64
	sta $65
	lda #$00
	sta $6A
	jmp L_A436
L_A574
	lda $64
	and #$F0
	cmp $B1
	beq L_A589
	ldy $6A
	cpy #$09
	beq L_A589
	iny
	sty $6A
	lda #$40
	sta $7E
L_A589
	ldx #$01
	bne L_A5AA
L_A58D
	lda $1A
	bpl L_A589
	lda $56
	cmp #$1C
	bcc L_A59D
	sbc #$06
	tax
	jmp L_A5AA
L_A59D
	ldx $77
	lda $D010,x
	bne L_A589
	ldx #$0F
	stx $7D
	ldx #$A9
L_A5AA
	txa
	pha
	jsr L_B221
	pla
	sta $56
	lda #$20
	jsr L_B223
L_A5B7
	ldy #$00
	ldx $51
	cpx #$0B
	bcs L_A605
	lda $0500,x
	cmp #$0A
	beq L_A5CA
	cmp #$0B
	bne L_A605
L_A5CA
	lda $C1
	bne L_A5FD
	bit $29
	bmi L_A5D6
	lda $76
	bne L_A605
L_A5D6
	lda $0C,x
	sbc #$3C
	cmp #$1C
	bcc L_A607
	sta $C2
	lda #$09
	sta $7F
	ldy $0516,x
	dey
	dey
	dey
	lda $42,x
	ldx #$FE
	and #$08
	bne L_A5F8
	ldx #$02
	tya
	adc #$09
	tay
L_A5F8
	stx $C0
	jmp L_A605
L_A5FD
	ldx $22
	bpl L_A605
	clc
	adc $C0
	tay
L_A605
	sty $C1
L_A607
	ldy #$00
	lda $50
	bmi L_A671
	bne L_A62A
	lda $3A
	cmp #$19
	bcc L_A671
	sbc #$06
	sta $40
	sty $3D
	lda $39
	ldx $38
	cpx #$06
	bcs L_A625
	adc #$09
L_A625
	sbc #$04
	jmp L_A652
L_A62A
	tax
	sec
	sbc #$11
	bcs L_A657
	lda $40
	adc L_B4AF,x
	sta $40
	lda $3D
	ldx $38
	cpx #$06
	bcs L_A64A
	adc $3F
	sta $3D
	lda $3C
	adc $3E
	jmp L_A652
L_A64A
	sbc $3F
	sta $3D
	lda $3C
	sbc $3E
L_A652
	sta $3C
	iny
	bne L_A65E
L_A657
	lsr
	lsr
	lsr
	clc
	adc #$02
	tay
L_A65E
	ldx $50
	inx
	cpx #$39
	bcc L_A66F
	ldx #$00
	ldy #$00
	lda $76
	beq L_A66F
	ldx #$FF
L_A66F
	stx $50
L_A671
	sty $3B
	ldy #$00
	lda #$08
	sta $D01F
	lda $D01F
	lsr
	bcs L_A693
	lda #$02
	sta $C6
	sty $29
	sty $2A
L_A688
	lda $09
	and #$01
	sta $77
	ldx #$79
	jmp L_A15D
L_A693
	lsr
	bcc L_A699
	lsr
	bcs L_A6DC
L_A699
	dec $25
	bpl L_A6DE
	ldx $09
	inx
	cpx #$08
	bcc L_A6A6
	ldx #$00
L_A6A6
	stx $09
	txa
	clc
	adc #$D1
	sty $102A
	sta $102B
	lda #$00
	sta $78
	sta $29
	sta $6A
	sta $75
	sta $77
	ldx #$02
	stx $C6
L_A6C2
	sta $63,x
	sta $6E,x
	dex
	bpl L_A6C2
	sta $7F
	stx $50
	jsr L_AF80
	jsr L_AF5B
	jsr L_B21A
	ldx #$25
	stx $2A
	ldy #$1E
L_A6DC
	sty $25
L_A6DE
	lda $76
	bmi L_A6ED
	cmp #$2F
	bne L_A6FD
	lda #$09
	sta $5E
L_A6EA
	jmp L_AE99
L_A6ED
	bit $29
	bpl L_A6EA
	lda #$80
	ldx $09
	cpx #$04
	bcc L_A6FB
	lda #$FE
L_A6FB
	sta $59
L_A6FD
	lda #$02
	sta $A9
L_A701
	dec $A9
	bmi L_A6EA
	lda $59
	cmp #$FE
	bcs L_A711
	adc $30
	sta $30
	bcc L_A701
L_A711
	ldy #$00
	lda $60
	cmp #$09
	bcs L_A71B
	ldy #$06
L_A71B
	sty $B5
	inc $2F
	lda $2F
	cmp #$20
	bcs L_A72B
	bit $23
	bpl L_A756
	bmi L_A759
L_A72B
	ldx #$00
	stx $2F
	stx $36
	stx $052D
	lda $23
	and #$04
	ora #$10
	sta $23
	ldx $5F
	stx $2C
	dec $5A
	beq L_A75C
	ldx $5D
	dex
	bne L_A756
	stx $2E
	lda $60
	lsr
	lda #$80
	bcs L_A754
	lda #$84
L_A754
	sta $23
L_A756
	jsr L_B183
L_A759
	jmp L_A7FB
L_A75C
	dec $5D
	bne L_A767
	jsr L_B194
	ldx #$10
	stx $5D
L_A767
	jsr L_B183
	ldx $5D
	dex
	bne L_A781
	stx $2D
	lda #$0D
	sta $5F
	lda $60
	lsr
	bcc L_A77D
	dec $052D
L_A77D
	lda #$36
	bne L_A7E0
L_A781
	lda $60
	lsr
	lda #$07
	bcs L_A7DC
	lda $2D
	dex
	bne L_A793
	cmp #$C0
	beq L_A79E
	bne L_A7B2
L_A793
	asl
	eor $2D
	bmi L_A7AC
	lda $AA
	and #$30
	bne L_A7B6
L_A79E
	lda $2D
	and #$80
	bne L_A7A6
	ora #$40
L_A7A6
	sta $2D
	lda #$00
	beq L_A7DC
L_A7AC
	lda #$C0
	bit $2D
	bvs L_A7B4
L_A7B2
	lda #$00
L_A7B4
	sta $2D
L_A7B6
	ldy #$0F
	lda $AA
	and #$0F
	cmp #$02
	bcs L_A7C2
	adc #$02
L_A7C2
	bit $2D
	bpl L_A7C7
	dey
L_A7C7
	ldx $60
	cpx #$14
	bcs L_A7CE
	dey
L_A7CE
	ldx $B5
	beq L_A7D4
	ldy #$08
L_A7D4
	sty $B1
	cmp $B1
	bcc L_A7DC
	lda $B1
L_A7DC
	sta $5F
	asl
	asl
L_A7E0
	ldy #$02
	sty $5A
	sta $34
	sec
	sbc $54
	beq L_A7FB
	bcc L_A7F3
	cmp #$20
	lda #$01
	bne L_A7F7
L_A7F3
	cmp #$E0
	lda #$FE
L_A7F7
	adc #$00
	sta $35
L_A7FB
	lda $35
	beq L_A826
	bpl L_A809
	lda $34
	cmp $54
	bcs L_A80F
	bcc L_A815
L_A809
	lda $54
	cmp $34
	bcc L_A815
L_A80F
	lda #$00
	sta $35
	beq L_A826
L_A815
	lda $54
	clc
	adc $35
	sta $54
	lda $53
	sec
	sbc $35
	sec
	sbc $35
	sta $53
L_A826
	bit $23
	bpl L_A83A
	lda #$00
	sta $C3
	ldx $2F
	lda L_BA8F,x
	clc
	adc $52
	tax
L_A837
	jmp L_A96A
L_A83A
	lda $052D
	beq L_A84F
	ldx $52
	cpx #$18
	bcs L_A848
	inx
	bne L_A837
L_A848
	cpx #$29
	bcc L_A84F
	dex
	bne L_A837
L_A84F
	ldx #$01
	ldy #$40
	lda $60
	cmp #$03
	bcs L_A85F
	ldx #$1C
	ldy #$24
	bne L_A885
L_A85F
	lsr
	bcc L_A86D
	lda $052D
	bne L_A86D
	lda $60
	cmp #$0A
	bcs L_A871
L_A86D
	ldy #$28
	bne L_A883
L_A871
	cmp #$14
	bcs L_A879
	ldx #$0D
	ldy #$34
L_A879
	lda $36
	beq L_A885
	bmi L_A883
	ldy #$28
	bne L_A885
L_A883
	ldx #$19
L_A885
	stx $C4
	sty $C5
	lda $AC
	and #$0F
	ldy $C3
	bne L_A89E
	cmp #$08
	lda #$01
	bcs L_A899
	lda #$FF
L_A899
	sta $C3
	jmp L_A8C4
L_A89E
	cmp #$08
	bcs L_A8A5
L_A8A2
	jmp L_A96C
L_A8A5
	cmp #$0D
	bne L_A8B1
	lda $C3
	eor #$FE
	sta $C3
	bne L_A8C4
L_A8B1
	cmp #$0F
	bne L_A8C4
	ldx #$0E
	bit $2D
	bpl L_A8BC
	dex
L_A8BC
	cpx $5F
	bcc L_A8A2
	cpx $2C
	bcc L_A8A2
L_A8C4
	lda $54
	cmp $34
	bcs L_A8CC
	lda $34
L_A8CC
	sta $C9
	lda #$40
	sec
	sbc $C9
	asl
	sta $C8
	ldx $4E
	lda $C3
	bpl L_A929
	lda $52
	cmp $C4
	bcs L_A8E5
	jmp L_A95F
L_A8E5
	cpx #$0B
	bcs L_A923
	lda $050B,x
	cmp #$08
	bcc L_A923
	lda $52
	bit $2D
	bpl L_A906
	bit $37
	bpl L_A8FE
	adc #$7F
	bne L_A90C
L_A8FE
	lda $C8
	lsr
	clc
	adc $52
	bne L_A90C
L_A906
	clc
	adc $C8
	clc
	adc $C9
L_A90C
	sta $B7
	lda $0516,x
	sec
	sbc #$17
	clc
	adc $B5
	ldy $0521,x
	beq L_A91F
	clc
	adc #$08
L_A91F
	cmp $B7
	bcs L_A95F
L_A923
	ldx $52
	dex
	jmp L_A96A
L_A929
	lda $52
	cmp $C5
	bcs L_A95F
	cpx #$0B
	bcs L_A967
	lda $050B,x
	cmp #$08
	bcc L_A967
	lda $52
	bit $2D
	bpl L_A94A
	bit $37
	bpl L_A94D
	adc #$3F
	adc $C9
	bne L_A94D
L_A94A
	clc
	adc $C9
L_A94D
	clc
	adc #$02
	sta $B7
	lda $0516,x
	sec
	sbc #$20
	sec
	sbc $B5
	cmp $B7
	bcs L_A967
L_A95F
	lda $C3
	eor #$FE
	sta $C3
	bne L_A96C
L_A967
	ldx $52
	inx
L_A96A
	stx $52
L_A96C
	bit $23
	bmi L_A9D7
	lda $2F
	bne L_A9D7
	lda $AC
	and #$20
	beq L_A9D7
	lda $60
	lsr
	bcc L_A989
	lda $AA
	and #$07
	tax
	lda L_BBCC,x
	bpl L_A9A4
L_A989
	ldx $5F
	cpx $2C
	bcc L_A991
	ldx $2C
L_A991
	cpx #$02
	bcc L_A9D7
	bit $2D
	bpl L_A9A1
	cpx #$05
	bcc L_A9D7
	txa
	adc #$0A
	tax
L_A9A1
	lda L_BBD4,x
L_A9A4
	sta $BD
	lda L_BBB2,x
	sta $BC
	tax
	lda L_BBEB,x
	sta $BE
	ldy $52
	lda $AC
	and #$80
	bmi L_A9BF
	cpy #$29
	bcc L_A9C5
	bcs L_A9C3
L_A9BF
	cpy #$18
	bcs L_A9C5
L_A9C3
	eor #$80
L_A9C5
	clc
	adc #$01
	sta $36
	txa
	asl
	tax
	lda L_BBF0,x
	sta $BA
	lda L_BBF1,x
	sta $BB
L_A9D7
	lda $3F04
	sec
	sbc #$30
	sta $3F04
	bcs L_A9F4
	ldx $3F05
	dex
	cpx #$20
	bcs L_A9EC
	ldx #$3E
L_A9EC
	cpx #$2F
	bne L_A9F1
	dex
L_A9F1
	stx $3F05
L_A9F4
	ldy $A7
	beq L_AA05
	ldy #$00
	sty $3F07
	sty $A7
	jsr L_B0C7
	jmp L_AA7A
L_AA05
	ldy $A8
	beq L_AA16
	ldy #$00
	sty $3F07
	sty $A8
	jsr L_B0D8
	jmp L_AA7A
L_AA16
	lda $A5
	cmp #$A2
	bcc L_AA45
	lda #$02
	sta $A5
	lda #$0E
	sta $A7
	sta $3FA6
	sta $3FA7
	sta $3FA8
	ldx #$4E
	stx $3F06
	ldx #$30
	stx $3F07
	ldx #$20
	stx $3F08
	jsr L_B0C7
	jsr L_B0C7
	jmp L_AA77
L_AA45
	jsr L_B0D8
	lda $A6
	cmp #$A2
	bcc L_AA77
	lda #$02
	sta $A6
	lda #$0E
	sta $A8
	sta $3FA6
	sta $3FA7
	sta $3FA8
	ldx #$4E
	stx $3F06
	ldx #$30
	stx $3F07
	ldx #$30
	stx $3F08
	jsr L_B0D8
	jsr L_B0D8
	jmp L_AA7A
L_AA77
	jsr L_B0C7
L_AA7A
	lda #$B8
	sta $A2
	lda $3F04
	sta $A3
	lda $3F05
	sta $A4
	lda #$00
	sta $B4
	lda $52
	bit $2D
	bmi L_AA95
	clc
	adc $54
L_AA95
	tax
	lsr
	lsr
	tay
	dey
	bit $2D
	bmi L_AAB9
	lda $36
	bpl L_AAB9
	lda $2F
	cmp $BE
	bcs L_AAB9
	tya
	pha
	ldy $BD
	jsr L_AFF4
	jsr L_B01A
	pla
	sec
	sbc $BC
	sbc $BD
	tay
L_AAB9
	jsr L_AFF4
	jsr L_B034
	lda $53
	bit $2D
	bpl L_AB37
	ldy $54
	cpy #$06
	bcs L_AAD2
	adc $54
	adc $54
	jmp L_AB37
L_AAD2
	stx $B7
	lsr
	clc
	adc $B7
	tax
	lsr
	lsr
	sec
	sbc $B4
	tay
	jsr L_AFF0
	adc #$02
	ldy $54
	cpy #$08
	bcs L_AAEC
	adc #$10
L_AAEC
	jsr L_B03B
	stx $B7
	lda $54
	asl
	adc $B7
	tax
	lsr
	lsr
	sec
	sbc $B4
	tay
	dey
	lda $54
	cmp #$08
	bcs L_AB0C
	jsr L_AFEC
	clc
	adc #$10
	bne L_AB31
L_AB0C
	lda $36
	beq L_AB2E
	lda $2F
	cmp $BE
	bcs L_AB2E
	lda $BD
	sec
	sbc $B4
	sta $B7
	tya
	sec
	sbc $B7
	sbc $BC
	pha
	ldy $B7
	jsr L_AFF4
	jsr L_B01A
	pla
	tay
L_AB2E
	jsr L_AFF4
L_AB31
	jsr L_B03B
	lda $53
	lsr
L_AB37
	stx $B7
	clc
	adc $B7
	tax
	lsr
	lsr
	sec
	sbc $B4
	tay
	jsr L_AFF0
	adc #$02
	jsr L_B034
	lda #$30
	sec
	sbc $B4
	tay
	bit $2D
	bmi L_AB73
	lda $36
	beq L_AB73
	bmi L_AB73
	lda $2F
	cmp $BE
	bcs L_AB73
	tya
	sec
	sbc $BD
	sbc $BC
	tay
	iny
	jsr L_AFF4
	jsr L_B01A
	lda $BD
	tay
	dey
L_AB73
	jsr L_AFF4
	lda $4F
	beq L_AB7C
	dec $4F
L_AB7C
	inc $3A
	inc $40
	inc $C2
	inc $0C
	inc $0D
	inc $0E
	inc $0F
	inc $10
	inc $11
	inc $12
	inc $13
	inc $14
	inc $15
	inc $16
	bne L_ABE1
	ldx $4D
	cpx #$0B
	bcs L_ABE1
	ldx #$09
L_ABA2
	lda $0C,x
	sta $0D,x
	lda $0516,x
	sta $0517,x
	lda $42,x
	sta $43,x
	lda $0500,x
	sta $0501,x
	lda $050B,x
	sta $050C,x
	lda $0521,x
	sta $0522,x
	dex
	bmi L_ABC9
	cpx $4D
	bcs L_ABA2
L_ABC9
	lda $33
	eor #$01
	sta $33
	inc $4D
	ldx $51
	cpx #$0B
	bcs L_ABD9
	inc $51
L_ABD9
	ldx $4E
	cpx #$0B
	bcs L_ABE1
	inc $4E
L_ABE1
	ldx $4E
	cpx #$0B
	bcs L_ABF3
	ldy $32
	dey
	bmi L_ABEF
	jmp L_AE94
L_ABEF
	ldy #$0B
	sty $4E
L_ABF3
	lda $2F
	and #$0F
	bne L_ABFD
	ldx $4D
	bne L_AC00
L_ABFD
	jmp L_AE96
L_AC00
	dex
	stx $4D
	stx $4E
	lda #$00
	sta $B8
	lda $23
	sta $42,x
	bpl L_AC23
	and #$04
	ora #$D2
	sta $0B
	lda #$07
	sta $B8
	ldy #$0E
	lda $54
	sec
	sbc #$06
	jmp L_AD37
L_AC23
	ldy #$01
	lda $2F
	beq L_AC3E
	lda $60
	sec
	sbc #$08
	bmi L_AC3B
	cmp #$20
	bcs L_AC62
	asl
	asl
	asl
	cmp $AB
	bcs L_AC62
L_AC3B
	jmp L_AD37
L_AC3E
	dey
	lda $5D
	clc
	adc $5A
	cmp #$12
	bcs L_AC3B
	lda $60
	cmp $CB
	bcc L_AC50
	lda $CB
L_AC50
	eor #$FF
	sec
	adc #$3F
	asl
	cmp $AB
	bcc L_AC62
	bit $AA
	bvs L_ACB9
	ldy #$0F
	bne L_AC8C
L_AC62
	lda $AB
	and #$07
	tax
	ldy L_BB1C,x
	ldx $60
	cpy #$07
	bne L_AC76
	cpx #$05
	bcs L_AC84
	ldy #$0D
L_AC76
	cpy #$0C
	bne L_AC84
	lda $2F
	bne L_AC82
	cpx #$03
	bcs L_AC84
L_AC82
	ldy #$08
L_AC84
	cpy #$0D
	bne L_AC8C
	lda #$05
	sta $B8
L_AC8C
	lda $5F
	cmp $2C
	bne L_ACBC
	sta $B3
	lda $60
	lsr
	bcc L_ACC2
	lda #$3F
	ldx $B8
	beq L_ACA1
	lda #$37
L_ACA1
	sbc $B5
	sta $B1
	lda $AA
	and #$3F
	clc
	adc $B5
	cmp $B1
	bcc L_ACB2
	lda $B1
L_ACB2
	clc
	adc $54
	bit $AA
	bmi L_AD29
L_ACB9
	jmp L_AD37
L_ACBC
	bcs L_ACC0
	lda $2C
L_ACC0
	sta $B3
L_ACC2
	ldx #$0E
	bit $2D
	bpl L_ACC9
	dex
L_ACC9
	cpx $B3
	bcs L_ACD5
	cpy #$07
	beq L_ACD5
	ldy #$01
	bne L_AD37
L_ACD5
	ldx $5D
	dex
	bne L_ACE0
	inc $B5
	inc $B5
	bne L_ACEC
L_ACE0
	ldx #$0D
	bit $2D
	bpl L_ACE8
	ldx #$0A
L_ACE8
	cpx $B3
	bcs L_ACF6
L_ACEC
	cpy #$0D
	bne L_ACF6
	lda #$00
	sta $B8
	ldy #$08
L_ACF6
	lda $B3
	asl
	asl
	beq L_AD10
	bit $2D
	bpl L_AD10
	eor #$FF
	adc #$41
	ldx $AA
	stx $37
	bpl L_AD1D
	eor #$FF
	adc #$80
	bne L_AD14
L_AD10
	bit $AA
	bmi L_AD19
L_AD14
	sec
	adc $B5
	bne L_AD37
L_AD19
	eor #$FF
	adc #$81
L_AD1D
	cpy #$0F
	sbc #$08
	sbc $B5
	ldx $B8
	beq L_AD29
	sbc #$08
L_AD29
	cpy #$0F
	beq L_AD37
	pha
	ldx $4E
	lda $42,x
	ora #$08
	sta $42,x
	pla
L_AD37
	ldx $4E
	clc
	adc #$20
	sta $CA
	lda $52
	bit $052D
	bpl L_AD51
	cmp #$18
	bcs L_AD4B
	lda #$18
L_AD4B
	cmp #$28
	bcc L_AD51
	lda #$28
L_AD51
	clc
	adc $CA
	sta $0516,x
	tya
	sta $0500,x
	sta $050B,x
	cmp #$08
	bne L_AD88
	lda $51
	cmp #$0B
	bcc L_AD88
	lda $5D
	cmp #$0E
	bcs L_AD88
	lda $AC
	and #$70
	bne L_AD88
	lda $60
	cmp #$0D
	bcc L_AD88
	lda #$0A
	sta $0500,x
	sta $050B,x
	lda #$00
	sta $C1
	stx $51
L_AD88
	lda L_BB60,y
	clc
	adc #$04
	sta $32
	lda L_BBA2,y
	sta $0521,x
	lda #$61
	sec
	sbc $32
	sta $0C,x
	lda $2F
	ora $38
	beq L_ADA6
L_ADA3
	jmp L_AE94
L_ADA6
	bit $23
	bpl L_ADCD
	lda #$0B
	sta $3A
	ldx #$05
	lda #$00
	sta $41
	sta $3F
	lda #$02
	sta $3E
	lda $AA
	and #$7F
	cmp #$40
	bcc L_ADC3
	inx
L_ADC3
	stx $38
	clc
	adc #$40
	sta $39
	jmp L_AE94
L_ADCD
	ldx $4E
	lda $0500,x
	cmp #$08
	bcc L_ADA3
	lda $60
	cmp #$07
	bcc L_ADA3
	lda $5D
	cmp #$05
	bcc L_ADA3
	cmp #$0E
	bcs L_ADA3
	lda $AC
	and #$C0
	bne L_ADA3
	ldx $5F
	cpx $2C
	bcc L_ADF4
	ldx $2C
L_ADF4
	cpx #$02
	bcc L_ADA3
	cpx #$0E
	bcs L_ADA3
	lda $AC
	lsr
	lsr
	lsr
	ldy $60
	cpy #$0A
	bne L_AE09
	eor #$07
L_AE09
	and #$06
	bne L_AE17
	bit $2D
	bmi L_AE17
	cpx #$08
	bcs L_AE17
	lda #$08
L_AE17
	tay
	lda L_B7F4,y
	sta $3E
	lda L_B7F5,y
	sta $3F
	ldy #$05
	bit $2D
	bpl L_AE3E
	lda $36
	bne L_AE94
	cpx #$0B
	bcs L_AE94
	cpx #$04
	bcc L_AE94
	lda $AC
	lsr
	bcc L_AE3A
	iny
L_AE3A
	lda #$4C
	bne L_AE83
L_AE3E
	lda $60
	lsr
	lda L_BFE4,x
	bcc L_AE6C
	lda $AC
	and #$1F
	cmp #$10
	bcc L_AE59
	adc #$57
	ldx $36
	beq L_AE56
	bpl L_AE5E
L_AE56
	iny
	bpl L_AE63
L_AE59
	ldx $36
	bpl L_AE63
	iny
L_AE5E
	eor #$FF
	sec
	adc #$78
L_AE63
	clc
	adc $52
	clc
	adc #$20
	jmp L_AE86
L_AE6C
	cmp #$50
	bcc L_AE79
	ldx $36
	beq L_AE76
	bpl L_AE7E
L_AE76
	iny
	bpl L_AE83
L_AE79
	ldx $36
	bpl L_AE83
	iny
L_AE7E
	eor #$FF
	sec
	adc #$98
L_AE83
	clc
	adc #$30
L_AE86
	sta $39
	sty $38
	lda #$0C
	sta $3A
	lda #$FF
	sta $50
	sta $41
L_AE94
	dec $32
L_AE96
	jmp L_A701
L_AE99
	lda $D40B
	cmp #$50
	bcs L_AE99
	jsr L_AFD0
	lda $3A
	cmp #$BC
	bcc L_AEAF
	ldy #$00
	sty $38
	sty $3A
L_AEAF
	sta $A3
	lda #$0D
	sta $A4
	lda $38
	asl
	tax
	lda L_B4D1,x
	sta $A1
	lda L_B4D2,x
	sta $A2
	ldy #$0A
	jsr L_B00F
	lda $18
	lsr
	lsr
	lsr
	and #$07
	tax
	lda L_BAC5,x
	sta $D012
	ldx $C2
	cpx #$1C
	bcc L_AEFA
	lda $0AFE,x
	and #$FC
	sta $0AFE,x
	lda $0AFF,x
	and #$FC
	sta $0AFF,x
	lda $0B00,x
	and #$FC
	ldy $C1
	beq L_AEF7
	ora #$03
L_AEF7
	sta $0B00,x
L_AEFA
	lda $40
	cmp #$BC
	bcc L_AF09
	ldy #$FF
	sty $50
	iny
	sty $3B
	sty $40
L_AF09
	sta $A3
	lda #$0C
	sta $A4
	lda $3B
	asl
	tax
	lda L_BAB7,x
	sta $A1
	lda L_BAB8,x
	sta $A2
	ldy #$0F
	jsr L_B00F
	ldy #$0D
	lda $5E
	asl
	tax
	lda L_BACD,x
	sta $A1
	lda L_BACE,x
	sta $A2
L_AF32
	lda ($A1),y
	sta $0EAA,y
	dey
	bpl L_AF32
	lda $D40B
	cmp #$07
	bcs L_AF52
	lda $2A
	bne L_AF48
	jsr L_AF5B
L_AF48
	jsr L_B05C
	lda $77
	bne L_AF55
	jsr L_B07C
L_AF52
	jmp L_A197
L_AF55
	jsr L_B068
	jmp L_A197
L_AF5B
	ldx #$00
	ldy $6A
	beq L_AF75
	lda $7E
	beq L_AF6C
	and #$08
	beq L_AF6C
	dey
	beq L_AF75
L_AF6C
	lda #$9C
L_AF6E
	sta $1033,x
	inx
	dey
	bne L_AF6E
L_AF75
	lda #$00
L_AF77
	sta $1033,x
	inx
	cpx #$09
	bcc L_AF77
	rts
L_AF80
	lda $09
	ror
	bcs L_AF8E
	jsr L_B06E
	lda #$DB
	ldx #$D0
	bne L_AF95
L_AF8E
	jsr L_B068
	lda #$4F
	ldx #$50
L_AF95
	sta $100B
	stx $1012
	lda $09
	lsr
	tax
	lda L_B494,x
	sta $66
	sta $71
	lda L_B498,x
	sta $67
	sta $72
	lda L_B49C,x
	sta $68
	sta $73
	lda L_B4A0,x
	sta $69
	sta $74
	lda L_B4A4,x
	sta $60
	sta $6B
	lda L_B4A8,x
	sta $62
	sta $6D
	lda #$00
	sta $61
	sta $6C
	rts
L_AFD0
	lda $23
	and #$04
	eor #$D6
	ldx $4E
	cpx #$0B
	bcs L_AFE8
	ldy $42,x
	bpl L_AFE8
	ldy $0C,x
	cpy #$5C
	bcs L_AFE8
	eor #$04
L_AFE8
	sta $D016
	rts
L_AFEC
	lda #$AA
	bne L_AFFA
L_AFF0
	lda #$FF
	bne L_AFFA
L_AFF4
	lda $4F
	bne L_AFEC
	lda #$55
L_AFFA
	sty $B6
	dey
	bmi L_B009
L_AFFF
	sta ($A3),y
	dey
	bpl L_AFFF
	lda $B6
	jsr L_B04B
L_B009
	txa
	and #$03
	asl
	asl
	rts
L_B00F
	tya
	bmi L_B019
L_B012
	lda ($A1),y
	sta ($A3),y
	dey
	bpl L_B012
L_B019
	rts
L_B01A
	ldy $BC
	dey
L_B01D
	lda ($BA),y
	sta ($A3),y
	dey
	bpl L_B01D
	lda $BA
	clc
	adc $BC
	sta $BA
	bcc L_B02F
	inc $BB
L_B02F
	lda $BC
	jmp L_B04B
L_B034
	ldy $4F
	beq L_B03B
	clc
	adc #$10
L_B03B
	sta $A1
	ldy #$01
	lda ($A1),y
	sta ($A3),y
	dey
	lda ($A1),y
	sta ($A3),y
	dey
	lda #$02
L_B04B
	pha
	clc
	adc $A3
	sta $A3
	bcc L_B055
	inc $A4
L_B055
	pla
	clc
	adc $B4
	sta $B4
	rts
L_B05C
	lda #$90
	sta $B1
	ldx #$61
	ldy #$23
L_B064
	lda #$02
	bne L_B086
L_B068
	lda #$50
	ldy #$0C
	bne L_B080
L_B06E
	lda $09
	and #$0E
	asl
	adc #$80
	tax
	lda #$D0
	ldy #$0C
	bne L_B082
L_B07C
	lda #$10
	ldy #$02
L_B080
	ldx #$63
L_B082
	sta $B1
	lda #$03
L_B086
	bit $29
	bmi L_B0C6
	sta $B2
L_B08C
	lda $00,x
	lsr
	lsr
	lsr
	lsr
	bne L_B0AF
	sta $1000,y
	iny
	lda $00,x
	and #$0F
	bne L_B0BA
	sta $1000,y
	iny
	inx
	dec $B2
	bne L_B08C
	beq L_B0C6
L_B0A9
	lda $00,x
	lsr
	lsr
	lsr
	lsr
L_B0AF
	clc
	adc $B1
	sta $1000,y
	iny
	lda $00,x
	and #$0F
L_B0BA
	clc
	adc $B1
	sta $1000,y
	iny
	inx
	dec $B2
	bne L_B0A9
L_B0C6
	rts
L_B0C7
	ldy #$03
	ldx $A6
L_B0CB
	lda L_B0E9,y
	sta $3F04,x
	inx
	dey
	bpl L_B0CB
	inc $A6
	rts
L_B0D8
	ldy #$03
	ldx $A5
L_B0DC
	lda L_B0ED,y
	sta $3F04,x
	inx
	dey
	bpl L_B0DC
	inc $A5
	rts
L_B0E9
	.byte $30,$00,$4E,$0E
L_B0ED
	.byte $20,$00,$4E,$0E
L_B0F1
	lda L_BAE1,x
	sta $4D,x
	dex
	bpl L_B0F1
	stx $17
	ldx #$0B
	lda #$00
	sta $A1
	sta $C7
L_B103
	ldy #$BC
	stx $A2
L_B107
	sta ($A1),y
	dey
	bne L_B107
	inx
	cpx #$10
	bcc L_B103
	lda #$00
	ldx #$20
L_B115
	stx $A2
L_B117
	sta ($A1),y
	iny
	bne L_B117
	inx
	cpx #$3F
	bcc L_B115
	inc $C7
	lda #$00
	ldx #$21
L_B127
	sta $2B,x
	dex
	bpl L_B127
	inx
L_B12D
	sta $0500,x
	inx
	bne L_B12D
	ldy #$06
	lda $BF
	bne L_B13B
	ldy #$12
L_B13B
	ldx #$06
L_B13D
	lda #$FF
	sta $0EDB,y
	lda #$FC
	sta $0FDB,y
	dey
	dex
	bpl L_B13D
	ldx #$09
	ldy #$09
	lda $BF
	bne L_B155
	ldy #$10
L_B155
	lda #$0C
L_B157
	sta $0BCC,y
	dey
	dex
	bpl L_B157
	lda #$17
	sta $32
	lda #$0E
	sta $0515
	lda #$4A
	sta $16
	lda $60
	lsr
	lda #$D6
	bcs L_B174
	lda #$D2
L_B174
	sta $0B
	and #$84
	sta $4C
	sta $23
	lda #$0A
	sta $4D
	sta $4E
	rts
L_B183
	lda $AB
	asl
	asl
	asl
	asl
	asl
	eor $AB
	asl
	rol $AA
	rol $AC
	rol $AB
	rts
L_B194
	ldx $60
	cpx #$50
	bcc L_B19C
	ldx #$4E
L_B19C
	lda $66
	sta $AD
	lda $67
	sta $AE
	lda $68
	sta $AF
	lda $69
	sta $B0
	lda $AA
	sta $66
	lda $AB
	sta $67
	lda $AC
	sta $68
	lda $52
	sta $69
	inx
	stx $60
	rts
L_B1C0
	sty $7B
	sta $7A
	lda $4C
	eor $23
	and #$04
	beq L_B1F8
	lda $2E
	beq L_B1D9
	bit $23
	bpl L_B1F8
	jsr L_B194
	bne L_B1F8
L_B1D9
	bit $23
	bmi L_B1F8
	ldx $60
	dex
	cpx #$4E
	bne L_B1E6
	ldx #$50
L_B1E6
	stx $60
	lda $AD
	sta $66
	lda $AE
	sta $67
	lda $AF
	sta $68
	lda $B0
	sta $69
L_B1F8
	lda #$06
	sta $5E
	lda #$FE
	ldx #$00
L_B200
	sta $76
	stx $2A
	jsr L_B221
	lda #$0B
	sta $51
	ldx $C2
	lda $0B00,x
	and #$FC
	sta $0B00,x
	lda #$01
	sta $56
	rts
L_B21A
	lda #$FF
	sta $18
	tax
	bne L_B200
L_B221
	lda #$00
L_B223
	ldx $56
	dex
	beq L_B246
	cpx #$1B
	bcs L_B22E
	ldx #$1B
L_B22E
	sta $0B01,x
	sta $0B02,x
	sta $0B03,x
	sta $0B04,x
	sta $0B05,x
	sta $0B06,x
	sta $0B07,x
	sta $0B08,x
L_B246
	rts
L_B247
	lda $09
	and #$01
	beq L_B260
	eor $77
	sta $77
	ldx #$0A
L_B253
	lda $60,x
	pha
	lda $6B,x
	sta $60,x
	pla
	sta $6B,x
	dex
	bpl L_B253
L_B260
	rts
L_B261
	sta $A1
	lda #$00
	sta $A2
	sta $A4
	lda $09
	and #$0E
	asl
	adc #$80
	sta $A3
	ldy #$00
L_B274
	lda ($A1),y
	cmp ($A3),y
	bcc L_B297
	bne L_B281
	iny
	cpy #$03
	bcc L_B274
L_B281
	ldy #$02
L_B283
	lda ($A1),y
	sta ($A3),y
	dey
	bpl L_B283
	ldy #$0F
L_B28C
	sty $A0
	jsr L_B298
	sta a:$0090,y
	dey
	bpl L_B28C
L_B297
	rts
L_B298
	lda #$00
	ldx #$0E
	clc
L_B29D
	adc $80,x
	eor $A0
	dex
	bpl L_B29D
	rts
	.byte $D8,$A5,$C6,$F0,$10,$C6,$C6,$A9,$40,$8D,$00,$D2,$A9,$AF,$8D,$01
	.byte $D2,$A2,$00,$F0,$0B,$A5,$24,$C9,$02,$90,$0E,$A2,$00,$8E,$01,$D2
	.byte $8E,$03,$D2,$8E,$05,$D2,$4C,$D8,$B3,$A0,$39,$A5,$7B,$A6,$7A,$F0
	.byte $23,$CA,$F0,$08,$A0,$1F,$E0,$02,$B0,$07,$A0,$11,$38,$6A,$AA,$D0
	.byte $08,$F0,$02,$A0,$3F,$18,$69,$A0,$AA,$C6,$7B,$D0,$5A,$A9,$00,$85
	.byte $7A,$4C,$4C,$B3,$A5,$76,$D0,$52,$A5,$5B,$C9,$40,$B0,$29,$A4,$7B
	.byte $D0,$02,$A0,$3F,$88,$84,$7B,$A6,$5C,$86,$04,$C9,$04,$B0,$0D,$26
	.byte $04,$2A,$26,$04,$2A,$49,$FF,$69,$20,$0A,$D0,$05,$C0,$1C,$90,$07
	.byte $98,$0A,$A8,$A2,$AF,$D0,$20,$A5,$59,$4A,$4A,$4A,$4A,$49,$FF,$38
	.byte $69,$1F,$A8,$AD,$2C,$05,$C9,$1B,$90,$04,$CE,$2C,$05,$A8,$A5,$19
	.byte $29,$03,$AA,$BD,$AC,$B4,$AA,$8C,$00,$D2,$8E,$01,$D2,$A6,$7C,$F0
	.byte $11,$C6,$7C,$8A,$4A,$18,$69,$04,$29,$0F,$69,$80,$AA,$AD,$0A,$D2
	.byte $09,$18,$A4,$7F,$F0,$13,$C6,$7F,$24,$29,$30,$0D,$98,$18,$69,$46
	.byte $AA,$49,$0E,$69,$04,$29,$0F,$0A,$0A,$8D,$02,$D2,$8E,$03,$D2,$A2
	.byte $00,$A5,$7D,$F0,$0F,$C6,$7D,$49,$FF,$38,$69,$1C,$0A,$85,$04,$0A
	.byte $65,$04,$A2,$A8,$A4,$7E,$F0,$13,$88,$84,$7E,$98,$29,$0F,$18,$69
	.byte $A0,$AA,$98,$4A,$4A,$4A,$4A,$A8,$B9,$E1,$B4,$8D,$04,$D2,$8E,$05
	.byte $D2,$A2,$00,$24,$29,$30,$1C,$A5,$50,$30,$18,$F0,$16,$C9,$11,$B0
	.byte $08,$AA,$BD,$C0,$B4,$A2,$AC,$D0,$07,$A2,$8C,$AD,$0A,$D2,$09,$20
	.byte $8D,$06,$D2,$8E,$07,$D2,$E6,$18,$D0,$13,$E6,$29,$A5,$29,$29,$C7
	.byte $85,$29,$29,$07,$D0,$07,$E6,$78,$D0,$03,$38,$66,$78,$A0,$3F,$A2
	.byte $C0,$A5,$78,$2A,$A9,$03,$90,$05,$A9,$00,$A8,$A2,$40,$8D,$1D,$D0
	.byte $8E,$0E,$D4,$8C,$00,$D4,$A2,$01,$8E,$1B,$D0,$CA,$8E,$03,$D0,$A2
	.byte $84,$A5,$24,$C9,$02,$B0,$0B,$A5,$31,$F0,$07,$C6,$31,$4A,$90,$02
	.byte $A2,$42,$8E,$18,$D0,$A9,$20,$8D,$17,$D0,$20,$D0,$AF,$A5,$C7,$D0
	.byte $0B,$A9,$00,$8D,$16,$D0,$8D,$17,$D0,$8D,$18,$D0,$A9,$00,$8D,$02
	.byte $D4,$A9,$3F,$8D,$03,$D4,$A9,$44,$A2,$E7,$A4,$2A,$F0,$25,$A4,$27
	.byte $88,$98,$AE,$B3,$3F,$A4,$26,$88,$10,$19,$E8,$E0,$D7,$90,$02,$A2
	.byte $4B,$E0,$9B,$B0,$0A,$E0,$7E,$90,$06,$D0,$06,$A9,$EC,$D0,$02,$A9
	.byte $00,$A0,$07,$85,$27,$8E,$B3,$3F,$84,$26,$8C,$04,$D4,$4C,$62,$E4
L_B485
	pha
	lda #$00
	sta $D20E
	pla
	rti
L_B48D
	.byte $84,$D6,$D6,$1A,$26,$26,$44
L_B494
	.byte $E3,$20,$80,$B4
L_B498
	.byte $D4,$83,$C1,$6D
L_B49C
	.byte $F7,$B5,$7F,$C0
L_B4A0
	.byte $20,$21,$20,$21
L_B4A4
	.byte $01,$05,$14,$32
L_B4A8
	.byte $01,$05,$20,$50,$00,$83,$86
L_B4AF
	.byte $84,$00,$00,$00,$00,$01,$00,$01,$00,$01,$00,$01,$00,$01,$01,$01
	.byte $01,$0C,$0E,$11,$15,$19,$1E,$24,$2B,$34,$3E,$4A,$59,$6B,$80,$9A
	.byte $B9,$DE
L_B4D1
	.byte $00
L_B4D2
	.byte $B9,$4C,$B9,$1A,$B9,$4C,$B9,$E9,$B9,$F4,$B9,$FF,$B9,$0A,$BA,$30
	.byte $40,$50,$60
L_B4E5
	.byte $04,$04,$04,$04,$08,$08,$08,$08,$08,$08,$1C,$1C,$06,$06,$06,$06
	.byte $06,$04,$04,$04,$FF,$FF,$FF,$FF,$FF,$FF,$FF
L_B500
	cld
	pha
	txa
	pha
	tya
	pha
	lda $D40B
	cmp #$3F
	bcc L_B510
	jmp L_B72A
L_B510
	lda #$FF
	sta $1A
	sta $1B
	sta $1C
	sta $1D
	sta $1E
	sta $20
	sta $D40A
	sta $21
	sta $22
	sta $1F
	lda $5B
	lsr
	lsr
	lsr
	clc
	adc #$5C
	sta $D005
	lda $57
	sta $D002
	clc
	adc #$04
	sta $D006
	lda #$00
	sta $D013
	lda #$8E
	ldx $77
	bne L_B54A
	lda #$1E
L_B54A
	sta $D014
	lda $39
	sta $D001
	lda $C1
	sta $D004
	lda $3C
	sta $D000
	ldy $4D
	ldx #$5D
	bne L_B565
L_B562
	ldy $06
	iny
L_B565
	sty $06
L_B567
	sta $D40A
	txa
	cmp a:$000C,y
	bcs L_B575
	inx
	bne L_B567
	beq L_B5E3
L_B575
	stx $04
	inx
	beq L_B5E3
	lda $0516,y
	sta $D003
	lda #$00
	sta $0EBC,x
	sta $0EBD,x
	lda a:$0042,y
	sta $07
	sta $D40A
	and #$08
	beq L_B596
	lda #$10
L_B596
	clc
	adc $0500,y
	tay
	lda L_BB40,y
	sta $00
	inx
	beq L_B5E3
	ldy $06
	lda $0521,y
	sta $D00B
	lda a:$000C,y
	sta $05
	sta $D40A
	lda $050B,y
	tay
	lda L_BB30,y
	sta $02
	lda $05
	clc
	adc L_BB60,y
	sec
	sbc $04
	inx
	beq L_B5E3
	tay
	bmi L_B562
L_B5CB
	lda ($00),y
	sta $0EBC,x
	sta $D40A
	bit $07
	bpl L_B5DD
	lda L_B4E5,y
	sta $D016
L_B5DD
	lda ($02),y
	sta $D015
	inx
L_B5E3
	beq L_B60B
	dey
	bpl L_B5CB
	ldy $06
	lda $D00A
	and #$08
	beq L_B5F3
	sty $1C
L_B5F3
	sta $D40A
	bit $07
	bpl L_B602
	lda $0B
	sta $D016
	jmp L_B60A
L_B602
	lda $D00F
	lsr
	bcc L_B60A
	sty $1F
L_B60A
	inx
L_B60B
	beq L_B66B
	lda $D00E
	lsr
	bcc L_B615
	sty $1E
L_B615
	and #$04
	beq L_B61B
	sty $1D
L_B61B
	lda $D007
	lsr
	sta $D40A
	eor a:$0042,y
	and #$01
	eor a:$0042,y
	sta a:$0042,y
	inx
	beq L_B66B
	lda $D008
	and #$04
	beq L_B639
	sty $21
L_B639
	lda $D000
	and #$03
	beq L_B642
	sty $22
L_B642
	lda $D005
	sta $D40A
	and #$02
	beq L_B64E
	sty $20
L_B64E
	lda $D006
	lsr
	bcc L_B656
	sty $1B
L_B656
	lda $D002
	and #$03
	beq L_B65F
	sty $1A
L_B65F
	sta $D01E
	iny
	inx
	beq L_B669
	jmp L_B565
L_B669
	stx $0A
L_B66B
	sta $D40A
	stx $D001
	stx $D000
	stx $D004
	stx $D019
	lda #$3E
	sta $D400
	lda #$1E
	sta $D013
	ldx #$1E
	stx $D016
	lda #$8E
	sta $D017
	ldy $79
	beq L_B697
	ldy $77
	beq L_B697
	tax
L_B697
	stx $D018
	lda $76
	beq L_B6AD
	ora $29
	bmi L_B6AD
	lda $18
	and #$30
	bne L_B6AD
	lda #$06
	sta $D016,y
L_B6AD
	lda #$08
	sta $D409
	lda #$04
	sta $D40A
	sta $D01B
	lda #$06
	sta $D01A
	ldy $06
	cpy #$0B
	bcs L_B727
	lda #$0A
	ldx $0A
	sta $0A
	beq L_B727
	lda $D007
	lsr
	eor a:$0042,y
	and #$01
	eor a:$0042,y
	sta a:$0042,y
	lda $D008
	and #$04
	beq L_B6E5
	sty $21
L_B6E5
	lda $D000
	and #$03
	beq L_B6EE
	sty $22
L_B6EE
	lda $D002
	and #$03
	beq L_B6F7
	sty $1A
L_B6F7
	lda $D006
	lsr
	bcc L_B6FF
	sty $1B
L_B6FF
	lda $D00E
	lsr
	bcc L_B707
	sty $1E
L_B707
	and #$04
	beq L_B70D
	sty $1D
L_B70D
	lda $D00F
	lsr
	bcc L_B715
	sty $1F
L_B715
	lda $D005
	and #$02
	beq L_B71E
	sty $20
L_B71E
	lda $D00A
	and #$08
	beq L_B727
	sty $1C
L_B727
	jmp $E462
L_B72A
	ldx #$00
	lda #$3F
	sta $D400
	sta $D40A
	lda #$0C
	sta $D016
	stx $D01A
	lda #$06
	sta $D409
	lda $BF
	bne L_B74B
	sta $D40A
	sta $D40A
L_B74B
	ldx #$03
	stx $D00B
	lda $27
	sta $D003
	adc #$15
	tay
	ldx #$06
L_B75A
	sta $D40A
	sty $D002
	lda L_B48D,x
	sta $D015
	sta $D014
	dey
	dex
	bpl L_B75A
	sta $D40A
	sta $D01E
	jmp $E462
L_B776
	.byte $70,$F0,$30,$4E
L_B77A
	.byte $10,$46,$00,$10,$00,$06,$06,$A0,$00,$56,$4B,$B8,$41,$00,$3F,$50
	.byte $46,$00,$10,$30,$06,$06,$D0,$20,$56,$4B,$B8,$41,$00,$3F,$0C,$0C
	.byte $0C,$0C,$0C,$0C,$48,$48,$48,$48,$48,$48,$0C,$0C,$0C,$0C,$0C,$0C
	.byte $48,$48,$48,$48,$48,$48,$B0,$B0,$B0,$80,$80,$B0,$B0,$2A,$2A,$2A
	.byte $B0,$B0,$B0,$B0,$16,$B0,$B0,$2A,$2A,$2A,$AC,$AC,$9C,$9C,$8C,$8C
	.byte $A8,$A8,$32,$32,$00,$00,$00,$00,$22,$14,$14,$12,$12,$14,$14,$18
	.byte $18,$12,$12,$14,$14,$12,$22,$22,$22,$22,$22,$22,$22,$22,$18,$28
	.byte $3A,$4A,$6A,$7A,$9A,$AA,$BA,$CA,$EA,$FC
L_B7F4
	.byte $01
L_B7F5
	.byte $80,$00,$80,$01,$00,$02,$00,$04,$00,$FF,$FF,$AA,$FF,$AA,$55,$6A
	.byte $BF,$EA,$95,$5A,$AF,$FA,$A5,$56,$AB,$FE,$A9,$AA,$FF,$AA,$AA,$AA
	.byte $BF,$EA,$AA,$AA,$AF,$FA,$AA,$AA,$AB,$FE,$AA,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$3F,$3F,$3F,$3F,$3F,$07,$21,$2D,$25,$00,$2F,$36,$25
	.byte $32,$3F,$3F,$3F,$3F,$3F,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $12,$09,$16,$05,$12,$00,$12,$01,$09,$04,$19,$1A,$00,$22,$39,$00
	.byte $03,$21,$32,$2F,$2C,$00,$13,$28,$21,$37,$00,$00,$00,$00,$03,$2F
	.byte $30,$39,$32,$29,$27,$28,$34,$00,$3B,$3C,$3D,$3A,$18,$3B,$3C,$3D
	.byte $3E,$00,$00,$00,$1B,$1C,$1D,$1E,$1F,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$10,$32,$25,$33,$33,$00,$13,$14,$01,$12,$14,$00,$2B,$25,$39
	.byte $00,$00,$00,$00,$15,$33,$25,$00,$2A,$2F,$39,$33,$34,$29,$23,$2B
	.byte $00,$3B,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$1B,$1C,$1D,$1E,$1F,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FF,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$14,$48,$54,$2A,$89,$2A,$A4,$1A,$61
	.byte $8C,$23,$C4,$19,$29,$92,$8A,$45,$94,$8A,$2A,$91,$4A,$24,$12,$02
	.byte $14,$22,$11,$44,$82,$48,$81,$14,$42,$88,$22,$48,$14,$41,$24,$88
	.byte $22,$14,$41,$22,$84,$10,$08,$00,$00,$00,$04,$12,$48,$12,$44,$08
	.byte $10,$44,$10,$24,$02,$24,$40,$12,$48,$20,$04,$40,$00,$00,$00
L_B964
	.byte $10,$FE,$C6,$DE,$DE,$DE,$DE,$FE,$C6,$DE,$CE,$DE,$C6,$FE,$C6,$D6
	.byte $D6,$D6,$FE,$DE,$DE,$CE,$DE,$C6,$7C,$7C,$FC,$FE,$FF,$78,$30,$10
	.byte $10,$30,$38,$4F,$FF,$C6,$80,$0E,$04,$8E,$FF,$FF,$9F,$0E,$04,$1C
	.byte $07,$0E,$04,$8E,$FF,$FF,$9F,$0E,$04,$07,$1C,$3E,$3F,$7F,$FF,$1E
	.byte $0C,$08,$08,$0C,$1C,$F2,$FF,$63,$01,$70,$20,$71,$FF,$FF,$F9,$70
	.byte $20,$38,$E0,$70,$20,$71,$FF,$FF,$F9,$70,$20,$E0,$38,$00,$24,$24
	.byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$00
	.byte $00,$18,$18,$18,$24,$24,$24,$24,$24,$3C,$7E,$7E,$FF,$FF,$FF,$FF
	.byte $FF,$FF,$7E,$7E,$3C,$00,$00,$18,$1F,$18,$7E,$FF,$FF,$2A,$80,$2A
	.byte $00,$00,$18,$1F,$18,$7E,$FF,$FF,$54,$01,$54,$00,$00,$18,$F8,$18
	.byte $7E,$FF,$FF,$2A,$80,$2A,$00,$00,$18,$F8,$18,$7E,$FF,$FF,$54,$01
	.byte $54,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$00,$00,$00
	.byte $00,$00,$00,$18,$18,$18,$18,$00,$00,$00,$00,$00,$00,$00,$18,$3C
	.byte $3C,$3C,$3C,$18,$00,$00,$00,$00,$00,$00,$18,$3C,$3C,$3C,$3C,$3C
	.byte $3C,$18,$00,$00,$00,$00,$00,$18,$3C,$3C,$7E,$7E,$7E,$7E,$3C,$3C
	.byte $18,$00,$00,$00,$00,$3C,$7E,$7E,$FF,$FF,$FF,$FF,$FF,$FF,$7E,$7E
	.byte $3C,$08,$08,$08,$1C,$3E,$7F,$7F,$6B,$49,$08,$1C,$3E,$2A,$00,$08
	.byte $08,$08,$18,$3C,$3E,$3E,$2E,$0A,$08,$18,$3C,$2E,$02,$08,$08,$08
	.byte $0C,$1E,$3E,$3E,$3A,$28,$08,$0C,$1E,$3A,$20
L_BA8F
	.byte $00,$01,$FF,$FF,$00,$01,$00,$00,$01,$00,$01,$FF,$00,$FF,$FF,$FF
	.byte $00,$01,$01,$00,$01,$FF,$FF,$00,$00,$FF,$00,$00,$00,$01,$01,$00
L_BAAF
	.byte $00,$00,$01,$02,$05,$04,$07,$06
L_BAB7
	.byte $00
L_BAB8
	.byte $B9,$15,$BA,$1F,$BA,$2B,$BA,$38,$BA,$46,$BA,$55,$BA
L_BAC5
	.byte $1E,$2E,$3E,$4E,$6E,$7E,$9E,$BE
L_BACD
	.byte $00
L_BACE
	.byte $B9,$00,$B9,$4C,$B9,$34,$B9,$1C,$B9,$34,$B9,$4C,$B9,$81,$BA,$73
	.byte $BA,$65,$BA
L_BAE1
	.byte $0B,$0B,$02,$FF,$0B,$20,$14,$36,$00,$01,$7C,$00,$FE,$01,$FF,$FF
	.byte $11,$00,$0D,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$04,$01,$00
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$04,$80
L_BB0B
	.byte $00,$00,$00,$00,$00,$00,$00,$10,$06,$06,$15,$15,$06,$03,$50,$08
	.byte $75
L_BB1C
	.byte $0D,$08,$0D,$08,$07,$0D,$08,$0C
L_BB24
	.byte $00,$01,$03,$04,$05,$06,$00,$07,$09,$08,$0B,$0A
L_BB30
	.byte $00,$00,$00,$00,$00,$00,$00,$C4,$B0,$B0,$BA,$BA,$E0,$CA,$CF,$98
L_BB40
	.byte $00,$00,$4C,$34,$1C,$34,$4C,$85,$8B,$95,$8B,$95,$D5,$7D,$C1,$65
	.byte $00,$00,$4C,$34,$1C,$34,$4C,$A7,$AD,$B7,$AD,$B7,$D5,$9F,$C1,$65
L_BB60
	.byte $17,$05,$05,$05,$05,$05,$05,$05,$09,$09,$09,$09,$13,$07,$13,$17
L_BB70
	.byte $00,$1A,$00,$00,$00,$00,$00,$00,$10,$00,$00,$5B,$00,$00,$00,$00
	.byte $00,$00,$50,$00,$00,$E7,$E1,$ED,$E5,$C7,$C8,$C9,$C8,$CA,$00
L_BB8F
	.byte $83,$84,$85,$86,$00,$00,$00,$91,$00,$00,$00,$00,$D1,$00,$CB,$CC
	.byte $CD,$CC,$CE
L_BBA2
	.byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$03,$00
L_BBB2
	.byte $05,$08,$03,$04,$05,$06,$06,$08,$08,$0A,$08,$08,$0A,$0A,$0A,$0A
	.byte $03,$05,$06,$08,$08,$08,$0A,$0A,$0A,$0A
L_BBCC
	.byte $07,$04,$08,$06,$06,$04,$05,$04
L_BBD4
	.byte $04,$04,$04,$04,$04,$04,$05,$04,$05,$04,$07,$08,$06,$08,$09,$0A
	.byte $17,$16,$15,$14,$13,$15,$13
L_BBEB
	.byte $12,$14,$15,$0C,$0C
L_BBF0
	.byte $14
L_BBF1
	.byte $0E,$0E,$16,$16,$1E,$06,$BC,$2A,$BC,$5A,$BC,$BE,$BC,$BE,$BC,$12
	.byte $BD,$12,$BD,$C2,$BD,$0A,$AA,$AA,$42,$AA,$A9,$42,$A2,$A5,$42,$A2
	.byte $95,$50,$82,$95,$50,$0A,$55,$50,$2A,$55,$54,$29,$55,$54,$25,$55
	.byte $55,$25,$55,$55,$15,$55,$55,$15,$55,$AA,$AA,$AA,$BF,$6A,$AA,$AA
	.byte $FD,$5A,$AA,$AA,$F5,$56,$AA,$EA,$F5,$55,$AA,$FB,$D5,$55,$6A,$FF
	.byte $D5,$55,$5A,$BF,$D5,$55,$5A,$BF,$55,$55,$56,$AF,$55,$55,$55,$AD
	.byte $55,$55,$55,$6D,$55,$55,$55,$5D,$55,$AA,$BA,$AE,$AA,$AA,$6A,$BA
	.byte $AE,$AA,$A9,$5A,$BE,$AF,$AA,$A9,$5A,$BF,$AB,$AA,$A9,$5A,$AF,$AB
	.byte $EA,$A5,$5A,$AF,$AB,$EA,$A5,$56,$AB,$AA,$EA,$A5,$56,$AB,$AA,$FA
	.byte $A5,$56,$A9,$AA,$BA,$A5,$56,$A9,$AA,$BE,$A5,$56,$A5,$6A,$A6,$95
	.byte $56,$A5,$6A,$A6,$95,$55,$95,$5A,$96,$95,$55,$95,$5A,$95,$95,$55
	.byte $55,$5A,$95,$95,$55,$55,$5A,$95,$95,$55,$55,$56,$55,$55,$55,$55
	.byte $56,$55,$55,$55,$55,$56,$55,$55,$55,$55,$56,$55,$55,$AA,$AA,$AA
	.byte $AA,$AA,$00,$6A,$AA,$AA,$A2,$AA,$01,$5A,$AA,$AA,$82,$A8,$01,$5A
	.byte $A8,$AA,$0A,$A8,$05,$56,$A8,$28,$0A,$A8,$05,$56,$AA,$08,$2A,$A0
	.byte $15,$56,$AA,$80,$6A,$00,$55,$55,$AA,$81,$6A,$01,$55,$55,$AA,$01
	.byte $58,$05,$55,$55,$6A,$05,$58,$15,$55,$55,$58,$15,$54,$55,$55,$55
	.byte $58,$15,$54,$55,$55,$55,$54,$55,$55,$55,$55,$55,$54,$55,$55,$55
	.byte $55,$55,$55,$55,$95,$55,$55,$55,$55,$6A,$55,$6A,$A9,$55,$55,$55
	.byte $55,$AA,$AA,$AA,$AA,$AF,$EA,$AB,$55,$AA,$AA,$AA,$AA,$AF,$AA,$AB
	.byte $D5,$6A,$AA,$AA,$AA,$AF,$AA,$AB,$F5,$6A,$AA,$AA,$AA,$BF,$AA,$AB
	.byte $FF,$5A,$AA,$FA,$AA,$BE,$AA,$AF,$FF,$5A,$AA,$FA,$AA,$BE,$AA,$AF
	.byte $FF,$5A,$AB,$EA,$AA,$FA,$AA,$AF,$FF,$56,$AF,$EA,$AA,$FA,$AA,$AF
	.byte $FD,$55,$AF,$AA,$AA,$EA,$AA,$AF,$FD,$55,$BD,$AA,$AB,$EA,$AA,$AF
	.byte $F5,$55,$75,$AA,$AB,$AA,$AA,$BF,$F5,$55,$75,$6A,$AB,$AA,$AA,$BF
	.byte $F5,$55,$55,$6A,$A9,$AA,$AA,$BF,$D5,$55,$55,$5A,$A5,$6A,$AA,$BF
	.byte $55,$55,$55,$5A,$95,$5A,$AA,$BF,$55,$55,$55,$56,$55,$55,$AA,$BD
	.byte $55,$55,$55,$56,$55,$55,$5A,$BD,$55,$55,$55,$55,$55,$55,$56,$B5
	.byte $55,$55,$55,$55,$55,$55,$55,$B5,$55,$55,$55,$55,$55,$55,$55,$75
	.byte $55,$55,$55,$55,$55,$55,$69,$55,$55,$55,$55,$55,$5A,$AA,$55,$5A
	.byte $AA,$95,$55,$55,$55,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$55,$55,$5A
	.byte $AA,$AA,$AA,$AA,$AA,$AA,$A9,$55,$55,$56,$AA,$AA,$AA,$AA,$AA,$AA
	.byte $A5,$55,$55,$56,$AA,$AA,$AA,$AA,$AA,$AA,$A5,$55,$55,$55,$AA,$AA
	.byte $AA,$AA,$AA,$AA,$15,$55,$55,$55,$6A,$AA,$AA,$AA,$AA,$AA,$15,$55
	.byte $55,$55,$6A,$AA,$AA,$AA,$AA,$A8,$15,$55,$55,$55,$5A,$AA,$AA,$AA
	.byte $AA,$A8,$55,$55,$55,$55,$5A,$AA,$AA,$AA,$AA,$A8,$55,$55,$55,$55
	.byte $55,$AA,$AA,$AA,$AA,$A0,$55,$55,$55,$55,$55,$6A,$AA,$AA,$AA,$A2
	.byte $AA,$A0,$01,$55,$55,$6A,$AA,$AA,$AA,$82,$AA,$A0,$05,$55,$55,$5A
	.byte $AA,$A8,$2A,$8A,$AA,$A0,$15,$55,$55,$56,$AA,$AA,$2A,$8A,$AA,$80
	.byte $15,$55,$55,$56,$AA,$AA,$0A,$0A,$AA,$80,$55,$55,$55,$56,$AA,$AA
	.byte $8A,$2A,$AA,$81,$55,$55,$55,$55,$AA,$AA,$80,$2A,$AA,$01,$55,$55
	.byte $55,$55,$7E,$AA,$80,$AA,$AA,$05,$55,$55,$55,$55,$5F,$AA,$80,$AA
	.byte $AA,$05,$55,$55,$55,$55,$57,$AA,$80,$6A,$A8,$15,$55,$55,$55,$55
	.byte $57,$EA,$81,$5A,$A8,$15,$55,$55,$55,$55,$55,$EA,$81,$56,$A8,$55
	.byte $55,$55,$55,$55,$55,$FA,$81,$55,$A0,$55,$55,$55,$55,$55,$55,$7A
	.byte $85,$55,$61,$55,$55,$55,$55,$55,$55,$7E,$85,$55,$59,$55,$55,$55
	.byte $55,$55,$55,$5E,$15,$55,$55,$55,$55,$55,$55,$55,$55,$5F,$15,$55
	.byte $55,$55,$55,$55,$55,$55,$55,$57,$15,$55,$55,$55,$55
L_BEEE
	.byte $00,$00,$00,$00,$00,$60,$60,$C0,$74,$26,$27,$25,$24,$00,$00,$00
	.byte $40,$C0,$C0,$40,$40,$00,$00,$00,$00,$00,$00,$01,$03,$06,$0C,$00
	.byte $2F,$61,$ED,$A9,$E9,$29,$2D,$00,$F0,$11,$53,$56,$5C,$58,$50,$00
	.byte $FE,$80,$3A,$A2,$BA,$8A,$BA,$00,$00,$00,$E9,$AD,$AF,$AB,$E9,$00
L_BF2E
	.byte $00,$E7,$B5,$E5,$B7,$B5,$E4,$00,$00,$3B,$92,$92,$12,$92,$BB,$00
	.byte $00,$8E,$D8,$50,$56,$DA,$8E,$00,$00,$E0,$80,$C0,$80,$80,$E0,$00
	.byte $7F,$4C,$4C,$4C,$4C,$40,$40,$4F,$FF,$00,$00,$00,$00,$00,$00,$00
	.byte $FF,$08,$08,$48,$C0,$43,$46,$EC,$FF,$19,$19,$19,$19,$01,$01,$F1
	.byte $48,$48,$4E,$48,$48,$4F,$40,$7F,$00,$00,$00,$00,$00,$00,$00,$FF
	.byte $18,$37,$61,$C7,$04,$07,$00,$FF,$81,$81,$E1,$81,$81,$81,$01,$FF
	.byte $00,$00,$EE,$A2,$EE,$88,$8E,$00,$00,$3C,$66,$66,$66,$66,$3C,$00
L_BF9E
	.byte $00,$00,$E4,$AC,$E4,$84,$8E,$00,$00,$00,$AE,$A4,$E4,$A4,$AE,$00
	.byte $08,$08,$1C,$3E,$6B,$49,$1C,$2A
L_BFB6
	.byte $00,$3C,$66,$0C,$18,$30,$7E,$00,$00,$18,$38,$18,$18,$18,$7E,$00
	.byte $00,$3C,$66,$3E,$06,$0C,$38,$00,$00,$3C,$66,$3C,$66,$66,$3C,$00
	.byte $00,$7E,$0C,$18,$0C,$66,$3C,$00,$00,$00,$00,$00,$00,$18
L_BFE4
	.byte $18,$00,$96,$04,$8C,$10,$8E,$0C,$7C,$20,$86,$14,$6C,$30,$FF,$FF
	.byte $FF,$FF,$FF,$FF,$FF,$FF
L_BFFA
	.byte $00,$A0
L_BFFC
	.byte $00
L_BFFD
	.byte $80
L_BFFE
	.byte $00,$A0

; End of cartridge image.
