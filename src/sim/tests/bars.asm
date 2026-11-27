; bars: 16 vertical colour bars (10 pixels each), palette colour i = R i, G i, B 15 - i,
; a square wave on audio channel 0. Expected frame (from frame 3, the fill takes 2 frames):
; bar i in colour i over all 102 lines.
	processor 6502
	include "lynx.h.asm"
LOAD = $0400
SCREEN = $C000
	bs93 LOAD
start:	lynx_init
	ldx #15
.pal:	lda green,x
	sta GREEN0,x
	lda bluered,x
	sta BLUERED0,x
	dex
	bpl .pal
	lda #<SCREEN
	sta DISPADRL
	lda #>SCREEN
	sta DISPADRH
	; fill 102 lines x 80 bytes: byte = colour (x / 10) in both nibbles
	lda #<SCREEN
	sta $00
	lda #>SCREEN
	sta $01
	ldx #102
.line:	ldy #0
.byte:	lda row,y
	sta ($00),y
	iny
	cpy #80
	bne .byte
	clc
	lda $00
	adc #80
	sta $00
	bcc .nc
	inc $01
.nc:	dex
	bne .line
	; audio channel 0: square wave (feedback tap 0 = toggle), 1 MHz / 2^n
	lda #$00
	sta MSTEREO
	lda #$40
	sta AUD0VOL
	lda #$01
	sta AUD0FEED
	lda #$00
	sta AUD0SHFT
	lda #$7F
	sta AUD0BKUP
	lda #$1A		; reload, count, integrate off, clock 8 us ... (bits 2:0 = 2: 4 us)
	sta AUD0CTL
.loop:	jmp .loop

green:	.byte $0,$1,$2,$3,$4,$5,$6,$7,$8,$9,$A,$B,$C,$D,$E,$F
bluered: .byte $F0,$E1,$D2,$C3,$B4,$A5,$96,$87,$78,$69,$5A,$4B,$3C,$2D,$1E,$0F	; blue high nibble, red low
; 160 pixels = 80 bytes, pixel x in colour x / 10 (two pixels per byte, the left one high)
row:
X	SET 0
	REPEAT 80
	.byte ((X * 2 / 10) << 4) | ((X * 2 + 1) / 10)
X	SET X + 1
	REPEND
END:
