; input: colour 0 (the whole screen) shows the buttons: red = JOYSTICK bits 7..4
; (up down left right), green = bits 3..0 (opt1 opt2 B A), blue = 15 while Pause.
	processor 6502
	include "lynx.h.asm"
LOAD = $0400
	bs93 LOAD
start:	lynx_init
	lda #$00
	sta DISPADRL
	lda #$C0
	sta DISPADRH
.loop:	lda JOYSTICK
	tax
	and #$0F
	sta GREEN0
	txa
	lsr
	lsr
	lsr
	lsr
	sta $10
	lda SWITCHES
	and #$01
	beq .np
	lda #$F0
.np:	ora $10
	sta BLUERED0
	jmp .loop
END:
