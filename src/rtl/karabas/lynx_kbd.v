`timescale 1ns / 1ps
`default_nettype wire

/*
 lynx_kbd.v (a7800_kbd.v of core-atari7800, one pad)

 The USB keyboard as the pad of the Lynx: the 6 keys of the HID report (KB_DAT0..5 of kg_mcu2,
 usage codes) to the bits of the kg_mcu2 joysticks (1 up, 2 down, 3 left, 4 right, 5 start, 6 A,
 7 B, 8 C, 9 X, 10 Y, 11 Z, 12 mode, 1 = pressed), ORed with them by the top:

   arrows, Z = A, X = B, 1 / C = C (Option 1), 2 / V = Y (Option 2), Enter / P = Start (Pause)
*/

module lynx_kbd (
	input wire clk,
	input wire [7:0] kb_dat0,
	input wire [7:0] kb_dat1,
	input wire [7:0] kb_dat2,
	input wire [7:0] kb_dat3,
	input wire [7:0] kb_dat4,
	input wire [7:0] kb_dat5,
	output reg [12:0] kb = 13'd0
);

function [12:0] key;
	input [7:0] k;
	begin
		key = 13'd0;
		case (k)
		8'h52: key[1] = 1'b1;          // up
		8'h51: key[2] = 1'b1;          // down
		8'h50: key[3] = 1'b1;          // left
		8'h4F: key[4] = 1'b1;          // right
		8'h28: key[5] = 1'b1;          // Enter: Start (Pause)
		8'h13: key[5] = 1'b1;          // P: Start (Pause)
		8'h1D: key[6] = 1'b1;          // Z: A
		8'h1B: key[7] = 1'b1;          // X: B
		8'h1E: key[8] = 1'b1;          // 1: C (Option 1)
		8'h06: key[8] = 1'b1;          // C: C (Option 1)
		8'h1F: key[10] = 1'b1;         // 2: Y (Option 2)
		8'h19: key[10] = 1'b1;         // V: Y (Option 2)
		default: ;
		endcase
	end
endfunction

always @(posedge clk)
	kb <= key(kb_dat0) | key(kb_dat1) | key(kb_dat2) | key(kb_dat3) | key(kb_dat4) | key(kb_dat5);

endmodule
