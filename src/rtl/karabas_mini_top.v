`timescale 1ns / 1ps
`default_nettype wire

/*
 Atari Lynx core for Karabas Mini before rev.G (HDMI, sigma-delta audio).
 Made by tools/mktops.py from karabas_minig_top.v (do not edit: change that one and run it): the same
 except the pins, the MCU link (MCU_SCK not on a clock pin) and the audio (AUDIO_L / AUDIO_R).
 The machine of AtariLynx_MiSTer (rtl/lynx, lynx_machine) with the board glue of karabas-go-modules.

 Clocks:
   kg_dcm (DCM_SP) on CLK_50MHZ: clk_m 64.0 MHz (50 * 32 / 25): the machine (MiSTer: 64 MHz, ce = 1/4
          inside), the SDRAM (SDR_CLK = clk_m inverted through an ODDR2), the mcu link, the loader,
          the pads, the SRAM of the frame buffer, the audio; its CLK0 (50 MHz, BUFG) feeds the PLL
   kg_pll on that 50 MHz, VCO 975 MHz (50 * 39 / 2):
     pll_clk<0> 65.0 MHz (/15): the video out (1024 x 768 at 60 Hz), the OSD, HDMI; FT_CLK_OUT 8.125 MHz
     pll_clk<1>, <2> 325 MHz (/3, 0 and 180 degrees): the HDMI serialiser
 clk_m and clk_65 are crossed with synchronisers, a toggle handshake and the line buffer of lynx_fb
 (TIG).

 Memory: the cartridge file (up to 1 MB) in the SDRAM (lynx_sdram, the controller of core-sms with a
 free-running cycle: refresh without reads); the 64 KB RAM, the register shadow and the boot ROM in
 block RAM inside the machine; the SRAM holds the three frame buffers of lynx_fb.

 The cartridge: the file of the core (type fileloader: .lnx / .o / .lyx in the atarilynx folder)
 through the file loader of kg_mcu2 (lynx_loader: into the SDRAM and, the same words, to the header
 parser of the machine, which copies a BS93 program into its RAM and starts it without the boot
 ROM); the machine is held in reset while a file comes and until the first one is in. The boot ROM
 (the user's lynxboot.img, 512 bytes, needed for .lnx carts): the FL item "Boot ROM" (slot 0, LD kind
 2) into the boot ROM of the machine (bios_wr).

 Sound: the 4 channels of Mikey (signed, stereo) + the ADC (PCM1808: the line in and the MIDI synth
 SAM2695 of the board, half scale) -> PCM5102, HDMI; the peaks of the mix to the mcu (audio_peaks).
 The base set of the board otherwise: FT_CLK_OUT 8.125 MHz, MIDI_TX idle, TAPE_OUT 0.

 Controls: the pads of kg_mcu2 and the keyboard (lynx_kbd): A, B, C / X = Option 1, Y / Z = Option
 2, Start = Pause; the directions turn with the picture (as the MiSTer top).

 Soft switches (core.json osd order):
   0 Rotate (Off / 90 / 270: MiSTer Horz / Vert / Vert180)   1 Boot ROM (FL slot 0: a file item takes
   its index too)   2 Reset
*/

module karabas_mini_top (
	input wire CLK_50MHZ,

	inout wire UART_RX,
	inout wire UART_TX,
	inout wire UART_CTS,
	inout wire ESP_RESET_N,
	inout wire ESP_BOOT_N,

	output wire [20:0] MA,
	inout wire [15:0] MD,
	output wire [1:0] MWR_N,
	output wire [1:0] MRD_N,

	output wire [1:0] SDR_BA,
	output wire [12:0] SDR_A,
	output wire SDR_CLK,
	output wire [1:0] SDR_DQM,
	output wire SDR_WE_N,
	output wire SDR_CAS_N,
	output wire SDR_RAS_N,
	inout wire [15:0] SDR_DQ,

	output wire SD_CS_N,
	output wire SD_CLK,
	output wire SD_DI,
	input wire SD_DO,
	input wire SD_DET_N,

	input wire [7:0] VGA_R,
	input wire [7:0] VGA_G,
	input wire [7:0] VGA_B,
	input wire VGA_HS,
	input wire VGA_VS,

	output wire [3:0] TMDS_P,
	output wire [3:0] TMDS_N,

	output wire FT_SPI_CS_N,
	output wire FT_SPI_SCK,
	input wire FT_SPI_MISO,
	output wire FT_SPI_MOSI,
	input wire FT_INT_N,
	input wire FT_CLK,
	input wire FT_DE,
	input wire FT_AUDIO,
	input wire FT_DISP,
	output wire FT_RESET,
	output wire FT_CLK_OUT,

	output wire [2:0] WA,
	output wire [1:0] WCS_N,
	output wire WRD_N,
	output wire WWR_N,
	output wire WRESET_N,
	inout wire [15:0] WD,

	output wire TAPE_OUT,
	input wire TAPE_IN,

	output wire AUDIO_L,
	output wire AUDIO_R,

	output wire ADC_CLK,
	inout wire ADC_BCK,
	inout wire ADC_LRCK,
	input wire ADC_DOUT,

	input wire MCU_CS_N,
	input wire MCU_SCK,
	inout wire MCU_MOSI,
	output wire MCU_MISO,
	inout wire [3:0] MCU_IO, // [1] INT of link v2, [2] sd2 cs_n, [3] ft cs_n

	output wire MIDI_TX,

	output wire MIDI_CLK,
	output wire MIDI_RESET_N,

	output wire FLASH_CS_N,
	input wire FLASH_DO,
	output wire FLASH_DI,
	output wire FLASH_SCK,
	output wire FLASH_WP_N,
	output wire FLASH_HOLD_N
);

// ------------------------------------------------------------------ unused

assign WA = 3'b000;
assign WCS_N = 2'b11;
assign WRD_N = 1'b1;
assign WWR_N = 1'b1;
assign WRESET_N = 1'b1;
assign WD = 16'bz;

assign TAPE_OUT = 1'b0;
assign UART_RX = 1'bz;
assign UART_TX = 1'bz;
assign UART_CTS = 1'bz;
assign MIDI_TX = 1'b1;
assign ESP_RESET_N = 1'bz;
assign ESP_BOOT_N = 1'bz;
assign MIDI_CLK = 1'b0;      // the SAM2695 synth: held in reset, no use for it here
assign MIDI_RESET_N = 1'b0;
assign FT_RESET = 1'b1;

assign FLASH_DI = 1'b1;
assign FLASH_SCK = 1'b0;
assign FLASH_WP_N = 1'b1;
assign FLASH_HOLD_N = 1'b1;

// ------------------------------------------------------------------ clocks

wire clk_m, clk_50, clk_65, clk_ser, clk_ser_n;
wire dcm_locked, pll_locked;
kg_dcm #(
	.CLKIN_PERIOD(20.0),
	.CLKFX_MULTIPLY(32),
	.CLKFX_DIVIDE(25),
	.IBUFG(1)
) dcm (
	.clk_in(CLK_50MHZ),
	.rst(1'b0),
	.clk_fx(clk_m),
	.clk_fx180(),
	.clk_0(clk_50),
	.locked(dcm_locked)
);

wire [5:0] pll_clk;
kg_pll #(
	.CLKIN_PERIOD(20.0),
	.DIVCLK_DIVIDE(2),
	.CLKFBOUT_MULT(39),
	.CLKOUT0_DIVIDE(15),
	.CLKOUT1_DIVIDE(3),
	.CLKOUT2_DIVIDE(3), .CLKOUT2_PHASE(180.0),
	.IBUFG(0),
	.BUFG_MASK(6'b000111)
) pll (
	.clk_in(clk_50),
	.rst(~dcm_locked),
	.clk_out(pll_clk),
	.locked(pll_locked)
);
assign clk_65 = pll_clk[0];
assign clk_ser = pll_clk[1];
assign clk_ser_n = pll_clk[2];
wire areset_async = ~(dcm_locked & pll_locked);
wire areset;
kg_sync #(.W(1), .STAGES(3), .INIT(1'b1)) sync_rst (.clk(clk_m), .d(areset_async), .q(areset));

// the clock of the FT812 (it must always have one): 65 / 8 = 8.125 MHz
reg [1:0] ft_div = 2'd0;
reg ft_q = 1'b0;
always @(posedge clk_65) begin
	ft_div <= ft_div + 2'd1;
	if (ft_div == 2'd3) ft_q <= ~ft_q;
end
ODDR2 oddr_ft_clk (.Q(FT_CLK_OUT), .C0(clk_65), .C1(~clk_65), .CE(1'b1), .D0(ft_q), .D1(ft_q), .R(1'b0), .S(1'b0));

// ------------------------------------------------------------------ MCU

// MCU_SCK is not on a clock pin before rev.G (CLOCK_DEDICATED_ROUTE = FALSE in the ucf)
wire mcu_sck = MCU_SCK, mcu_sck_ibufg = MCU_SCK;

// MCU link v2 (karabas-go-firmware docs/link_v2.md, kg_mcu2); INT on IO1
wire mcu_int;
assign MCU_IO[1] = mcu_int;
assign MCU_IO[0] = 1'bz;
assign MCU_IO[3:2] = 2'bzz;

wire matrix_cmd_wr;
wire [23:0] matrix_cmd;

wire [55:0] hid_kbd;
wire [15:0] joy_l16, joy_r16;
wire [1:0] ld_kind;
wire [7:0] ld_slot;
wire [7:0] ld_data;
wire [31:0] ld_addr;
wire ld_active, ld_wr;
wire dvi_only;
wire ft_cs_n, ft_mosi, ft_spi_on, sd2_cs_n, sd2_mosi;
wire [3*8-1:0] sw;
wire osd_wr, osd_en, osd_zoom;
wire [11:0] osd_waddr;
wire [7:0] osd_wdata;
wire [23:0] osd_fg, osd_bg;
wire [1:0] osd_alpha, osd_place;
wire [4:0] osd_px, osd_ph;
wire [3:0] osd_py;
wire [5:0] osd_pw;

kg_mcu2 #(
	.CAPS(16'h0000),
	.SW_N(3),
	.CS_FILTER(3),
	.ENABLE_OSD(1),
	.ENABLE_IMG(0),
	.ENABLE_AUX(1),      // MATRIX_CMD: the audio peaks
	.ENABLE_FT(1),
	.ENABLE_SD2(1)
) mcu (
	.CLK(clk_m),
	.N_RESET(~areset),

	.MCU_SCK(mcu_sck),
	.MCU_MOSI(MCU_MOSI),
	.MCU_MISO(MCU_MISO),
	.MCU_SS(MCU_CS_N),
	.MCU_INT(mcu_int),
	.MCU_SPI_FT_SS(MCU_IO[3]),
	.MCU_SPI_SD2_SS(MCU_IO[2]),

	.SW(sw), .SW_WR(), .SW_INDEX(), .SW_VALUE(), .HW_ID(), .DVI_ONLY(dvi_only), .CORE_BUILD(), .FW_BUILD(),
	.BUSY(), .BTNS(), .RELOAD_REQ(1'b0), .RELOAD_CORE(8'd0),

	.KBD(hid_kbd), .KBD_WR(), .PS2_CODE(), .PS2_KIND(), .PS2_WR(),
	.MS_X(), .MS_Y(), .MS_Z(), .MS_B(), .MS_WR(),
	.JOY_L(joy_l16), .JOY_R(joy_r16), .JOY_WR(),
	.PS2_CMD(16'h0000), .PS2_CMD_WR(1'b0),

	.LD_KIND(ld_kind), .LD_SLOT(ld_slot), .LD_SIZE(), .LD_EXT(), .LD_START(), .LD_ACTIVE(ld_active), .LD_END(),
	.LD_ADDR(ld_addr), .LD_DATA(ld_data), .LD_WR(ld_wr), .LD_READY(1'b1),

	.OSD_WR(osd_wr), .OSD_WADDR(osd_waddr), .OSD_WDATA(osd_wdata), .OSD_EN(osd_en),
	.OSD_FG(osd_fg), .OSD_BG(osd_bg), .OSD_ALPHA(osd_alpha), .OSD_PX(osd_px), .OSD_PY(osd_py),
	.OSD_PW(osd_pw), .OSD_PH(osd_ph), .OSD_PLACE(osd_place), .OSD_ZOOM(osd_zoom),

	.SDC_IMG_MOUNTED(), .SDC_IMG_SIZE(),
	.SDC_RD(8'd0), .SDC_WR(8'd0), .SDC_SECTOR(32'd0),
	.SDC_BUSY(), .SDC_DONE(), .SDC_ERROR(), .SDC_SLOT(),
	.SDC_BYTE_IN_STROBE(), .SDC_BYTE_ADDR(),
	.SDC_BYTE_IN_DATA(), .SDC_BYTE_OUT_DATA(8'd0),
	.IMG_WP(), .IMG_PHYS_WR(), .IMG_PHYS(), .IMG_FLUSH(), .FDD_CHNG_WR(), .FDD_CHNG(),
	.FDD_CHNG_REQ(1'b0), .FDD_CHNG_DS(2'd0),
	.BK_MOUNT(1'b0), .BK_FLUSHED(), .BK_SLOT(3'd0), .BK_SIZE(32'd0),
	.BK_KIND(8'd0), .BK_RESULT(),
	.IMG_ACTIVE(),

	.PORT_OUT_DATA(), .PORT_OUT_WR(), .PORT_OUT_READY(4'b1111), .PORT_IN_DATA(32'd0), .PORT_IN_WR(4'd0),
	.PORT_CFG(128'd0), .PORT_IN_FULL(), .PORT_STAT(), .PORT_STAT_WR(),
	.RTC_A(8'd0), .RTC_DI(8'd0), .RTC_CS(1'b0), .RTC_WR_N(1'b1), .RTC_DO(),
	.MATRIX_CMD(matrix_cmd), .MATRIX_CMD_WR(matrix_cmd_wr), .DEBUG_ADDR(16'd0), .DEBUG_DATA(16'd0),

	.FT_SPI_ON(ft_spi_on), .FT_VGA_ON(), .FT_RESET(), .FT_SCK(), .FT_MOSI(ft_mosi), .FT_MISO(FT_SPI_MISO),
	.FT_CS_N(ft_cs_n),
	.SD2_SCK(), .SD2_MOSI(sd2_mosi), .SD2_MISO(SD_DO), .SD2_CS_N(sd2_cs_n)
);

assign FT_SPI_CS_N = ft_spi_on ? ft_cs_n : 1'b1;
assign FT_SPI_SCK = ft_spi_on ? mcu_sck_ibufg : 1'b1;
assign FT_SPI_MOSI = ft_spi_on ? ft_mosi : 1'b1;
assign SD_CS_N = sd2_cs_n;
assign SD_DI = sd2_mosi;
assign SD_CLK = mcu_sck_ibufg;

// ------------------------------------------------------------------ soft switches (the SW registers of kg_mcu2)

wire [1:0] sw_rot = sw[0*8 +: 2];       // 0 Off, 1 90 (Vert), 2 270 (Vert180)
wire sw_reset = sw[2*8];

// ------------------------------------------------------------------ cartridge

wire file_active = ld_active && ld_kind == 2'd1;
wire file_wr = ld_wr && ld_kind == 2'd1;

wire [23:0] sdr_waddr;
wire [15:0] sdr_wdata;
wire sdr_we, sdr_we_ack;
wire [19:0] rom_waddr, romsize;
wire [15:0] rom_wdata;
wire rom_wren, loading, cart_ready;
lynx_loader loader (
	.clk(clk_m),
	.file_active(file_active), .file_wr(file_wr), .file_addr(ld_addr), .file_data(ld_data),
	.sdr_waddr(sdr_waddr), .sdr_din(sdr_wdata), .sdr_we(sdr_we),
	.rom_waddr(rom_waddr), .rom_wdata(rom_wdata), .rom_wren(rom_wren), .romsize(romsize),
	.loading(loading), .cart_ready(cart_ready)
);

// ------------------------------------------------------------------ boot ROM (FL slot 0)

wire bios_wr = ld_wr && ld_kind == 2'd2 && ld_slot == 8'd0 && ld_addr[31:9] == 23'd0;
wire bios_active = ld_active && ld_kind == 2'd2 && ld_slot == 8'd0;

// reset: the PLL, the Reset item, while a cartridge or the boot ROM loads, until the first cartridge
// is in; then 1024 clocks more
reg [10:0] rst_cnt = 11'd0;
reg m_reset = 1'b1;
always @(posedge clk_m) begin
	if (areset || sw_reset || loading || bios_active || !cart_ready)
		rst_cnt <= 11'd0;
	else if (rst_cnt != 11'h7FF)
		rst_cnt <= rst_cnt + 11'd1;
	m_reset <= rst_cnt != 11'h7FF;
end

// ------------------------------------------------------------------ pads

// mcu JOY_L / JOY_R: [0] connected, [1] up, [2] down, [3] left, [4] right, [5] start, [6] A, [7] B,
// [8] C, [9] X, [10] Y, [11] Z, [12] mode (1 = pressed); the keyboard the same way
wire [12:0] kb;
lynx_kbd kbd (
	.clk(clk_m),
	.kb_dat0(hid_kbd[15:8]), .kb_dat1(hid_kbd[23:16]), .kb_dat2(hid_kbd[31:24]),
	.kb_dat3(hid_kbd[39:32]), .kb_dat4(hid_kbd[47:40]), .kb_dat5(hid_kbd[55:48]),
	.kb(kb)
);
wire [12:0] pad = joy_l16[12:0] | joy_r16[12:0] | kb;
wire p_up = pad[1], p_down = pad[2], p_left = pad[3], p_right = pad[4];
// the directions turn with the picture (the MiSTer top: orientation 1 = Vert, 2 = Vert180)
wire j_up    = sw_rot == 2'd1 ? p_right : sw_rot == 2'd2 ? p_left  : p_up;
wire j_down  = sw_rot == 2'd1 ? p_left  : sw_rot == 2'd2 ? p_right : p_down;
wire j_left  = sw_rot == 2'd1 ? p_down  : sw_rot == 2'd2 ? p_up    : p_left;
wire j_right = sw_rot == 2'd1 ? p_up    : sw_rot == 2'd2 ? p_down  : p_right;

// ------------------------------------------------------------------ the machine (clk_m)

wire [19:0] rom_addr;
wire rom_req, rom_ack;
wire [7:0] rom_byte;
wire [13:0] pixel_addr;
wire [11:0] pixel_data;
wire pixel_we;
wire [15:0] m_aud_l, m_aud_r;

lynx_machine machine (
	.clk(clk_m),
	.reset(m_reset),
	.pause(1'b0),
	.rom_addr(rom_addr), .rom_byte(rom_byte), .rom_req(rom_req), .rom_ack(rom_ack),
	.romsize(romsize), .romwrite_data(rom_wdata), .romwrite_addr(rom_waddr), .romwrite_wren(rom_wren),
	.bios_wraddr(ld_addr[8:0]), .bios_wrdata(ld_data), .bios_wr(bios_wr),
	.pixel_addr(pixel_addr), .pixel_data(pixel_data), .pixel_we(pixel_we),
	.audio_l(m_aud_l), .audio_r(m_aud_r),
	.joy_up(j_up), .joy_down(j_down), .joy_left(j_left), .joy_right(j_right),
	.key_a(pad[6]), .key_b(pad[7]),
	.option1(pad[8] | pad[9]), .option2(pad[10] | pad[11]),
	.key_pause(pad[5])
);

// ------------------------------------------------------------------ SDRAM (clk_m)

// the cycle of the controller: every 8 clocks (an access or a refresh)
reg [2:0] sdr_div = 3'd0;
always @(posedge clk_m) sdr_div <= sdr_div + 3'd1;

// a request of the machine: rd high from rom_req until the data (a rising edge starts the read)
wire sdr_rdy;
reg sdr_rd = 1'b0, sdr_busy = 1'b0, sdr_rdy_d = 1'b1;
reg [19:0] sdr_raddr = 20'd0;
reg rom_ack_r = 1'b0;
always @(posedge clk_m) begin
	rom_ack_r <= 1'b0;
	sdr_rdy_d <= sdr_rdy;
	if (rom_req && !sdr_busy) begin
		sdr_busy <= 1'b1;
		sdr_rd <= 1'b1;
		sdr_raddr <= rom_addr;
	end
	else if (sdr_busy && sdr_rd && !sdr_rdy) begin
		sdr_rd <= 1'b0;             // the controller took it
	end
	else if (sdr_busy && !sdr_rd && sdr_rdy && !sdr_rdy_d) begin
		sdr_busy <= 1'b0;
		rom_ack_r <= 1'b1;
	end
end
assign rom_ack = rom_ack_r;

wire sdr_cs_n;
lynx_sdram sdram (
	.SDRAM_DQ(SDR_DQ),
	.SDRAM_A(SDR_A),
	.SDRAM_DQML(SDR_DQM[0]),
	.SDRAM_DQMH(SDR_DQM[1]),
	.SDRAM_BA(SDR_BA),
	.SDRAM_nCS(sdr_cs_n),
	.SDRAM_nWE(SDR_WE_N),
	.SDRAM_nRAS(SDR_RAS_N),
	.SDRAM_nCAS(SDR_CAS_N),
	.init(areset),
	.clk(clk_m),
	.clkref(sdr_div[2]),
	.raddr({ 5'd0, sdr_raddr }),
	.rd(sdr_rd),
	.rd_rdy(sdr_rdy),
	.dout(rom_byte),
	.waddr(sdr_waddr),
	.din(sdr_wdata),
	.we(sdr_we),
	.we_ack(sdr_we_ack)
);
// FLASH_CS_N (T3) is the SDRAM /CS of Mini G2 (rev G: tied low on the board)
assign FLASH_CS_N = sdr_cs_n;
// the chip clock: clk_m inverted
ODDR2 oddr_sdr_clk (.Q(SDR_CLK), .C0(clk_m), .C1(~clk_m), .CE(1'b1), .D0(1'b0), .D1(1'b1), .R(1'b0), .S(1'b0));

// ------------------------------------------------------------------ video

wire [1:0] rot_65;
kg_sync #(.W(2), .STAGES(2)) sync_rot (.clk(clk_65), .d(sw_rot), .q(rot_65));

wire [23:0] vid_rgb;
wire vid_hs, vid_vs, vid_de;
lynx_fb fb (
	.clk(clk_m),
	.pixel_addr(pixel_addr),
	.pixel_data(pixel_data),
	.pixel_we(pixel_we),
	.MA(MA),
	.MD(MD),
	.MWR_N(MWR_N),
	.MRD_N(MRD_N),
	.clk_65(clk_65),
	.rot(rot_65),
	.rgb(vid_rgb),
	.hs(vid_hs),
	.vs(vid_vs),
	.de(vid_de)
);

// the bitmap OSD of link v2 (kg_l2_osd_overlay): written in clk_m, drawn in clk_65
wire [23:0] osd_rgb;
wire osd_hs, osd_vs, osd_de;
kg_l2_osd_overlay osd (
	.wclk(clk_m),
	.osd_wr(osd_wr), .osd_waddr(osd_waddr), .osd_wdata(osd_wdata), .osd_en(osd_en),
	.osd_fg(osd_fg), .osd_bg(osd_bg), .osd_alpha(osd_alpha), .osd_px(osd_px), .osd_py(osd_py),
	.osd_pw(osd_pw), .osd_ph(osd_ph), .osd_place(osd_place), .osd_zoom(osd_zoom),
	.icon_on(8'd0), .icon_act(8'd0),
	.clk(clk_65),
	.rgb_i(vid_rgb), .hs_i(vid_hs), .vs_i(vid_vs), .de_i(vid_de),
	.rgb_o(osd_rgb), .hs_o(osd_hs), .vs_o(osd_vs), .de_o(osd_de)
);

// ------------------------------------------------------------------ audio (clk_m)

// the ADC (PCM1808: the line in and the MIDI synth SAM2695 of the board): i2s_transceiver is the master
// on clk_m, BCK = clk_m / 16 (4 MHz), LRCK = BCK / 64 (62.5 kHz); SCKI = ADC_CLK = clk_m / 2
// (32 MHz = 512 fs), 24 bits; half of the scale into the mix
wire [23:0] adc_l, adc_r;
i2s_transceiver #(.mclk_sclk_ratio(16), .sclk_ws_ratio(64), .d_width(24)) adc (
	.reset_n(~areset),
	.mclk(clk_m),
	.sclk(ADC_BCK),
	.ws(ADC_LRCK),
	.sd_tx(),
	.sd_rx(ADC_DOUT),
	.l_data_tx(24'b0),
	.r_data_tx(24'b0),
	.l_data_rx(adc_l),
	.r_data_rx(adc_r)
);
reg adc_scki = 1'b0;
always @(posedge clk_m) adc_scki <= ~adc_scki;
ODDR2 oddr_adc (.Q(ADC_CLK), .C0(clk_m), .C1(~clk_m), .CE(1'b1), .D0(adc_scki), .D1(adc_scki), .R(1'b0), .S(1'b0));

function [15:0] sat16(input [17:0] v);
	sat16 = (v[17:15] == 3'b000 || v[17:15] == 3'b111) ? v[15:0] : v[17] ? 16'h8000 : 16'h7FFF;
endfunction
// the machine audio is signed (Mikey: 4 channels panned, the sum)
wire [17:0] mix_l = { {2{m_aud_l[15]}}, m_aud_l } + { {3{adc_l[23]}}, adc_l[23:9] };
wire [17:0] mix_r = { {2{m_aud_r[15]}}, m_aud_r } + { {3{adc_r[23]}}, adc_r[23:9] };

// 48 kHz of clk_m: 48 kHz / 64 MHz = 3 / 4000 exactly
reg [11:0] aud_acc = 12'd0;
reg [15:0] aud_l = 16'd0, aud_r = 16'd0;
reg aud_t = 1'b0;
always @(posedge clk_m) begin
	if (aud_acc >= 12'd4000 - 12'd3) begin
		aud_acc <= aud_acc + 12'd3 - 12'd4000;
		aud_l <= sat16(mix_l);
		aud_r <= sat16(mix_r);
		aud_t <= ~aud_t;
	end
	else
		aud_acc <= aud_acc + 12'd3;
end

// the level meters of the mcu: the peaks of the final mix (CMD_AUDIO_PEAKS_L / _R)
audio_peaks #(.PERIOD_BITS(19)) peaks (.clk(clk_m), .audio_l(aud_l), .audio_r(aud_r), .cmd_wr(matrix_cmd_wr), .cmd(matrix_cmd));

// no I2S DAC on this board: sigma-delta outputs into an RC filter, offset binary input
kg_sigma_delta_dac dac_l (.clk(clk_m), .reset(areset), .din({ ~aud_l[15], aud_l[14:0] }), .dout(AUDIO_L));
kg_sigma_delta_dac dac_r (.clk(clk_m), .reset(areset), .din({ ~aud_r[15], aud_r[14:0] }), .dout(AUDIO_R));

// into clk_65 for HDMI: the toggle of a new sample (the samples hold for 1333 clk_m)
reg [2:0] aud_ts = 3'd0;
reg aud_stb = 1'b0;
reg [23:0] hdmi_l = 24'd0, hdmi_r = 24'd0;
always @(posedge clk_65) begin
	aud_ts <= { aud_ts[1:0], aud_t };
	aud_stb <= aud_ts[2] != aud_ts[1];
	if (aud_ts[2] != aud_ts[1]) begin
		hdmi_l <= { aud_l, 8'd0 };
		hdmi_r <= { aud_r, 8'd0 };
	end
end

// ------------------------------------------------------------------ HDMI

wire dvi_only_65;
kg_sync #(.W(1), .STAGES(3)) sync_dvi (.clk(clk_65), .d(dvi_only), .q(dvi_only_65));

// OUTPUT_REG / INPUT_REG: registers around the encoders (1024 x 768: negative syncs, VESA)
hdmi_tx #(.SAMPLE_FREQ(48000), .INPUT_REG(1), .OUTPUT_REG(1)) hdmi (
	.clk(clk_65),
	.sclk(clk_ser),
	.sclk_n(clk_ser_n),
	.reset(areset_async),
	.rgb(osd_rgb),
	.vsync(~osd_vs),
	.hsync(~osd_hs),
	.de(osd_de),
	.audio_en(~dvi_only_65),
	.audio_l(hdmi_l),
	.audio_r(hdmi_r),
	.audio_clk(aud_stb),
	.tx_clk_n(TMDS_N[3]),
	.tx_clk_p(TMDS_P[3]),
	.tx_d_n(TMDS_N[2:0]),
	.tx_d_p(TMDS_P[2:0])
);

endmodule
