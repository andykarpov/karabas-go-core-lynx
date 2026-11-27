`timescale 1ns / 1ps
`default_nettype wire

/*
 lynx_loader.v

 The cartridge file (.lnx, .o / BS93, a headerless .lyx) from the file loader of kg_mcu2 (bytes at
 byte addresses, LD kind 1) into the SDRAM at 0 (the whole file, the header too, as the MiSTer top:
 the cart of the machine adds 64 to its addresses when the file has a LYNX header) and, the same
 words, to the romwrite port of the machine (header.vhd: the LYNX / BS93 header, a BS93 program is
 copied into the RAM of the machine), as ioctl_* of MiSTer: 16-bit words { odd byte, even byte } at
 the even byte address, romsize = the address of the last word.

 A word goes when its odd byte comes, or the last even byte at the end of the file; the SDRAM write
 is a we / we_ack toggle (the mcu gives a byte every few hundred clocks at most: no back pressure).
 The machine is held in reset by the top while loading. cart_ready: a file came.
*/

module lynx_loader (
	input  wire        clk,
	input  wire        file_active,
	input  wire        file_wr,
	input  wire [31:0] file_addr,
	input  wire [7:0]  file_data,

	output reg  [23:0] sdr_waddr = 24'd0,     // word address
	output reg  [15:0] sdr_din = 16'd0,
	output reg         sdr_we = 1'b0,         // toggles

	output reg  [19:0] rom_waddr = 20'd0,     // byte address of the word
	output reg  [15:0] rom_wdata = 16'd0,
	output reg         rom_wren = 1'b0,       // one clock
	output reg  [19:0] romsize = 20'd0,

	output wire        loading,
	output reg         cart_ready = 1'b0
);

reg active_d = 1'b0;
reg [7:0] lo = 8'd0;
reg       lo_have = 1'b0;
reg [19:0] lo_addr = 20'd0;
assign loading = file_active;

always @(posedge clk) begin
	active_d <= file_active;
	rom_wren <= 1'b0;

	if (file_active && !active_d) begin
		cart_ready <= 1'b0;
		lo_have <= 1'b0;
		romsize <= 20'd0;
	end

	if (file_wr && file_addr[31:20] == 12'd0) begin
		if (!file_addr[0]) begin
			lo <= file_data;
			lo_have <= 1'b1;
			lo_addr <= file_addr[19:0];
		end
		else begin
			lo_have <= 1'b0;
			sdr_waddr <= { 5'd0, file_addr[19:1] };
			sdr_din <= { file_data, lo };
			sdr_we <= ~sdr_we;
			rom_waddr <= { file_addr[19:1], 1'b0 };
			rom_wdata <= { file_data, lo };
			rom_wren <= 1'b1;
			romsize <= { file_addr[19:1], 1'b0 };
		end
	end

	if (!file_active && active_d) begin
		// an odd length: the last byte alone
		if (lo_have) begin
			lo_have <= 1'b0;
			sdr_waddr <= { 5'd0, lo_addr[19:1] };
			sdr_din <= { 8'hFF, lo };
			sdr_we <= ~sdr_we;
			rom_waddr <= lo_addr;
			rom_wdata <= { 8'hFF, lo };
			rom_wren <= 1'b1;
			romsize <= lo_addr;
		end
		cart_ready <= 1'b1;
	end
end

endmodule
