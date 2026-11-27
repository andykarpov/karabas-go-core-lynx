; Lynx hardware addresses for the test programs (Mikey $FD00.., Suzy $FC00..)
TIM0BKUP = $FD00	; horizontal timer
TIM0CTLA = $FD01
TIM2BKUP = $FD08	; vertical timer
TIM2CTLA = $FD09
AUD0VOL  = $FD20
AUD0FEED = $FD21
AUD0OUT  = $FD22
AUD0SHFT = $FD23
AUD0BKUP = $FD24
AUD0CTL  = $FD25
AUD0CNT  = $FD26
AUD0MISC = $FD27
MSTEREO  = $FD50
INTRST   = $FD80
DISPCTL  = $FD92
PBKUP    = $FD93
DISPADRL = $FD94
DISPADRH = $FD95
GREEN0   = $FDA0	; 16 x green (low nibble)
BLUERED0 = $FDB0	; 16 x blue (high nibble) red (low nibble)
MAPCTL   = $FFF9
IODIR    = $FD8A
IODAT    = $FD8B	; bit 1: the cartridge address data
SYSCTL1  = $FD87	; bit 0: the cartridge address strobe, bit 1: power
RCART0   = $FCB2	; a byte of the cartridge (bank 0), the counter + 1
CPUSLEEP = $FD91
JOYSTICK = $FCB0	; 7 up 6 down 5 left 4 right 3 opt1 2 opt2 1 B 0 A
SWITCHES = $FCB1	; 0 pause
; Suzy
VIDBASL  = $FC08
VIDBASH  = $FC09
COLLBASL = $FC0A
COLLBASH = $FC0B
SCBNEXTL = $FC10
SCBNEXTH = $FC11
SPRINIT  = $FC83
SUZYBUSEN = $FC90
SPRGO    = $FC91
SPRSYS   = $FC92

; BS93 header (the core copies the program to LOAD and starts it there, no boot ROM):
; $80 $08, load address (big endian), length incl. the header (big endian), "BS93"
	MAC bs93
	org {1} - 10
	.byte $80, $08, >{1}, <{1}, >(END - {1} + 10), <(END - {1} + 10), "BS93"
	ENDM

; the display set-up of the boot ROM: 159 + 1 us per line, 105 lines, 60 Hz, 4 bit colour, DMA on
	MAC lynx_init
	sei
	cld
	ldx #$FF
	txs
	lda #$9E
	sta TIM0BKUP
	lda #$18
	sta TIM0CTLA
	lda #$68
	sta TIM2BKUP
	lda #$1F
	sta TIM2CTLA
	lda #$29
	sta PBKUP
	lda #$0D
	sta DISPCTL
	ENDM
