`timescale 1ns / 1ps
`default_nettype wire

/*
 sim_board.v - the board path for the verilator simulation (sim_board.cpp), as karabas_minig_top.v:
 the file bytes (LD kind 1 of kg_mcu2) -> lynx_loader -> lynx_sdram -> sdram_model and the header
 parser of the machine; the boot ROM bytes (LD kind 2, slot 0) into the machine; the machine on
 clk_m reading its cartridge through the SDRAM handshake of the top; the pixels through lynx_fb and
 an SRAM model out as 1024 x 768 on clk_65 (two unrelated clocks of the harness). The same reset
 counter and SDRAM request logic as the top (keep them in step).
*/

module sim_board (
	input  wire        clk_m,
	input  wire        clk_65,
	input  wire [1:0]  ld_kind,
	input  wire        ld_active,
	input  wire        ld_wr,
	input  wire [31:0] ld_addr,
	input  wire [7:0]  ld_data,
	input  wire [1:0]  rot,
	input  wire [12:0] pad,

	output wire [23:0] rgb,
	output wire        hs,
	output wire        vs,
	output wire        de,
	output wire [15:0] aud_l,
	output wire        m_reset_o,
	output wire        cart_ready,
	output wire [31:0] sdram_errors
);

reg areset = 1'b1;
reg [7:0] por = 8'd0;
always @(posedge clk_m) begin
	if (por != 8'hFF) por <= por + 8'd1;
	areset <= por != 8'hFF;
end

// ------------------------------------------------------------------ as the top

wire file_active = ld_active && ld_kind == 2'd1;
wire file_wr = ld_wr && ld_kind == 2'd1;

wire [23:0] sdr_waddr;
wire [15:0] sdr_wdata;
wire sdr_we;
wire [19:0] rom_waddr, romsize;
wire [15:0] rom_wdata;
wire rom_wren, loading;
lynx_loader loader (
	.clk(clk_m),
	.file_active(file_active), .file_wr(file_wr), .file_addr(ld_addr), .file_data(ld_data),
	.sdr_waddr(sdr_waddr), .sdr_din(sdr_wdata), .sdr_we(sdr_we),
	.rom_waddr(rom_waddr), .rom_wdata(rom_wdata), .rom_wren(rom_wren), .romsize(romsize),
	.loading(loading), .cart_ready(cart_ready)
);

wire bios_wr = ld_wr && ld_kind == 2'd2 && ld_addr[31:9] == 23'd0;
wire bios_active = ld_active && ld_kind == 2'd2;

reg [10:0] rst_cnt = 11'd0;
reg m_reset = 1'b1;
always @(posedge clk_m) begin
	if (areset || loading || bios_active || !cart_ready)
		rst_cnt <= 11'd0;
	else if (rst_cnt != 11'h7FF)
		rst_cnt <= rst_cnt + 11'd1;
	m_reset <= rst_cnt != 11'h7FF;
end
assign m_reset_o = m_reset;

wire [19:0] rom_addr;
wire rom_req, rom_ack;
wire [7:0] rom_byte;
wire [13:0] pixel_addr;
wire [11:0] pixel_data;
wire pixel_we;
wire [15:0] aud_r;

lynx_machine machine (
	.clk(clk_m),
	.reset(m_reset),
	.pause(1'b0),
	.rom_addr(rom_addr), .rom_byte(rom_byte), .rom_req(rom_req), .rom_ack(rom_ack),
	.romsize(romsize), .romwrite_data(rom_wdata), .romwrite_addr(rom_waddr), .romwrite_wren(rom_wren),
	.bios_wraddr(ld_addr[8:0]), .bios_wrdata(ld_data), .bios_wr(bios_wr),
	.pixel_addr(pixel_addr), .pixel_data(pixel_data), .pixel_we(pixel_we),
	.audio_l(aud_l), .audio_r(aud_r),
	.joy_up(pad[1]), .joy_down(pad[2]), .joy_left(pad[3]), .joy_right(pad[4]),
	.key_a(pad[6]), .key_b(pad[7]),
	.option1(pad[8] | pad[9]), .option2(pad[10] | pad[11]),
	.key_pause(pad[5])
);

reg [2:0] sdr_div = 3'd0;
always @(posedge clk_m) sdr_div <= sdr_div + 3'd1;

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
		sdr_rd <= 1'b0;
	end
	else if (sdr_busy && !sdr_rd && sdr_rdy && !sdr_rdy_d) begin
		sdr_busy <= 1'b0;
		rom_ack_r <= 1'b1;
	end
end
assign rom_ack = rom_ack_r;

wire [15:0] sdr_dq;
wire [12:0] sdr_a;
wire [1:0] sdr_ba;
wire sdr_dqml, sdr_dqmh, sdr_cs_n, sdr_we_n, sdr_ras_n, sdr_cas_n;
lynx_sdram sdram (
	.SDRAM_DQ(sdr_dq), .SDRAM_A(sdr_a), .SDRAM_DQML(sdr_dqml), .SDRAM_DQMH(sdr_dqmh), .SDRAM_BA(sdr_ba),
	.SDRAM_nCS(sdr_cs_n), .SDRAM_nWE(sdr_we_n), .SDRAM_nRAS(sdr_ras_n), .SDRAM_nCAS(sdr_cas_n),
	.init(areset),
	.clk(clk_m),
	.clkref(sdr_div[2]),
	.raddr({ 5'd0, sdr_raddr }),
	.rd(sdr_rd),
	.rd_rdy(sdr_rdy),
	.dout(rom_byte),
	.waddr(sdr_waddr), .din(sdr_wdata), .we(sdr_we), .we_ack()
);

sdram_model model (
	.clk(clk_m), .dq(sdr_dq), .a(sdr_a), .ba(sdr_ba), .cs_n(sdr_cs_n), .ras_n(sdr_ras_n),
	.cas_n(sdr_cas_n), .we_n(sdr_we_n), .dqml(sdr_dqml), .dqmh(sdr_dqmh), .errors(sdram_errors)
);

// ------------------------------------------------------------------ video

wire [20:0] ma;
wire [15:0] md;
wire [1:0] mwr_n, mrd_n;
lynx_fb fb (
	.clk(clk_m),
	.pixel_addr(pixel_addr), .pixel_data(pixel_data), .pixel_we(pixel_we),
	.MA(ma), .MD(md), .MWR_N(mwr_n), .MRD_N(mrd_n),
	.clk_65(clk_65), .rot(rot),
	.rgb(rgb), .hs(hs), .vs(vs), .de(de)
);

// the SRAM (asynchronous, zero delay): reads while MRD_N is low, writes at the end of MWR_N low
reg [15:0] sram [0:65535];
assign md = mrd_n == 2'b00 ? sram[ma[15:0]] : 16'bzzzzzzzzzzzzzzzz;
reg mwr_d = 1'b1;
always @(posedge clk_m) begin
	mwr_d <= mwr_n[0];
	if (!mwr_n[0]) sram[ma[15:0]] <= md;
end

endmodule
