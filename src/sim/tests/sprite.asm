; sprite: Suzy draws one literal 4 bpp sprite, 16 x 8 pixels in colour 5, at x 72, y 47,
; into the black screen at $C000 (cleared by the program), palette colour 5 = red.
; Expected: rows 47..54, columns 72..87 colour 5, the rest colour 0.
	processor 6502
	include "lynx.h.asm"
LOAD = $0400
SCREEN = $C000
	bs93 LOAD
start:	lynx_init
	lda #$00
	sta GREEN0
	sta BLUERED0
	lda #$0F		; colour 5: red
	sta BLUERED0+5
	lda #$00
	sta GREEN0+5
	lda #<SCREEN
	sta DISPADRL
	sta VIDBASL
	lda #>SCREEN
	sta DISPADRH
	sta VIDBASH
	lda #$00
	sta COLLBASL
	lda #$A0
	sta COLLBASH
	; the screen RAM is 0 after the reset of the core (BRAM)
	lda #$F3
	sta SPRINIT
	lda #$01
	sta SUZYBUSEN
	lda #$20		; don't collide
	sta SPRSYS
	lda #<scb
	sta SCBNEXTL
	lda #>scb
	sta SCBNEXTH
	lda #$01
	sta SPRGO
	lda #$00
	sta CPUSLEEP	; the CPU sleeps until Suzy is done
.wait:	lda SPRSYS
	and #$01
	bne .wait
.loop:	jmp .loop

scb:	.byte $C4		; SPRCTL0: 4 bpp, normal sprite
	.byte $90		; SPRCTL1: literal, reload HSIZE / VSIZE, palette in the SCB
	.byte $20		; SPRCOLL: don't collide
	.word 0			; SCBNEXT: end of the list (high byte 0)
	.word sdata		; SPRDLINE
	.word 72		; HPOS
	.word 47		; VPOS
	.word $0100		; HSIZE 1.0
	.word $0100		; VSIZE 1.0
	.byte $01,$23,$45,$67,$89,$AB,$CD,$EF	; pen map: identity
sdata:
	REPEAT 8
	.byte 9, $55,$55,$55,$55,$55,$55,$55,$55	; 16 pixels of pen 5
	REPEND
	.byte 0
END:
