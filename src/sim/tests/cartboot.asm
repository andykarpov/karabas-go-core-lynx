; cartboot: an own boot ROM (512 bytes at $FE00, not Atari's) for the cartridge test: the display
; set-up, the palette of bars.asm, then 32 pages of 256 bytes of the cartridge (bank 0 through RCART0,
; the page shifted in through IODAT bit 1 / SYSCTL1 bit 0, as the boot ROM does) into the screen at
; $C000. With carttest.lyx (a headerless file of 8 KB: the bars picture, 80 bytes per line) the frame
; is the bars frame. The CPU starts at $FF80 (cpu.vhd: the entry of the boot ROM, not the vector).
	processor 6502
	include "lynx.h.asm"
SCREEN = $C000
PTR  = $00
PAGE = $02
	org $FE00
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
	sta PTR
	lda #>SCREEN
	sta DISPADRH
	sta PTR+1
	lda #$02		; IODAT bit 1 = output (the cartridge address data)
	sta IODIR
	lda #0
	sta PAGE
.page:	; shift the page in, bit 7 first: data on IODAT bit 1, a strobe pulse on SYSCTL1 bit 0
	ldx #8
	lda PAGE
	sta $03
.bit:	lda #0
	asl $03
	bcc .b0
	lda #$02
.b0:	sta IODAT
	lda #$03
	sta SYSCTL1
	lda #$02
	sta SYSCTL1
	dex
	bne .bit
	ldy #0
.byte:	lda RCART0
	sta (PTR),y
	iny
	bne .byte
	inc PTR+1
	inc PAGE
	lda PAGE
	cmp #32
	bne .page
.loop:	jmp .loop
nmi:
irq:	rti

green:	.byte $0,$1,$2,$3,$4,$5,$6,$7,$8,$9,$A,$B,$C,$D,$E,$F
bluered: .byte $F0,$E1,$D2,$C3,$B4,$A5,$96,$87,$78,$69,$5A,$4B,$3C,$2D,$1E,$0F

	org $FF80		; the core starts the CPU here after reset (cpu.vhd), as the boot ROM's entry
	jmp start
	org $FFFA
	.word nmi, start, irq
