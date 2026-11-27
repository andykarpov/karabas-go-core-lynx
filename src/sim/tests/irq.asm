; irq: the vertical timer (2) interrupts once per frame, the handler counts frames and
; puts the count into the green of colour 0 (the whole screen, RAM is 0).
; Vectors from RAM (MAPCTL bit 3). Expected: green steps by 1 per frame.
	processor 6502
	include "lynx.h.asm"
LOAD = $0400
COUNT = $10
	bs93 LOAD
start:	lynx_init
	lda #$08		; vectors from RAM
	sta MAPCTL
	lda #<irq
	sta $FFFE
	lda #>irq
	sta $FFFF
	lda #$00
	sta COUNT
	sta GREEN0
	sta BLUERED0
	sta DISPADRL
	lda #$C0
	sta DISPADRH
	lda #$9F		; timer 2 with its interrupt
	sta TIM2CTLA
	lda #$FF
	sta INTRST
	cli
.loop:	jmp .loop
irq:	pha
	lda #$04
	sta INTRST
	inc COUNT
	lda COUNT
	and #$0F
	sta GREEN0
	pla
	rti
END:
