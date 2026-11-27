`timescale 1ns / 1ps
`default_nettype wire

/*
 lynx_fb.v (after a7800_fb.v of core-atari7800 / sms_fb.v of core-sms)

 The picture of the Lynx (lynx_machine: pixel_addr = y * 160 + x of 160 x 102, RGB 4:4:4,
 pixel_we, all on clk = clk_m) through a frame buffer in the SRAM of the board, out as
 1024 x 768 at 60 Hz (VESA, 65 MHz):
   rot 0 (Horz):    160 x 102 scaled x 6 = 960 x 612 in the middle
   rot 1 (Vert):    102 x 160 scaled x 4 = 408 x 640, output (x, y) = source (y, 101 - x)
   rot 2 (Vert180): 102 x 160 scaled x 4,            output (x, y) = source (159 - y, x)
 (the orientations of the MiSTer top: Vert = videomode 1, Vert180 = videomode 2).
 The output does not follow the 50..79 Hz of the Lynx: three buffers, the reader shows the last
 complete frame (repeated or skipped as the rates differ), so no frame is torn (MiSTer: "Buffer
 video").

 Write side (clk, 64 MHz): the pixels go through a FIFO of 8 (the display DMA gives two pixels 4
 clocks apart, then nothing for 12) into the SRAM, one word per pixel at { buffer (2 bits),
 pixel_addr (14) }. A frame is complete when its pixel 16319 is written: it becomes the last
 complete one, and the next buffer is the one that is neither that nor the one the reader shows.

 SRAM (two 2M x 8 chips = 2M x 16, 10 ns, asynchronous) on clk (15.6 ns): a write is four clocks
 and has priority; a read holds the address two clocks (31 ns) and takes MD at the second edge,
 for the line requests of the reader (a source line: 160 or 102 reads; the pixels take half the
 SRAM time at most while the DMA runs, about 640 of the 10000 clocks of a Lynx line).

 Read side (clk_65): the VESA timing 1344 x 806 (1024 + 24 + 136 + 160, 768 + 3 + 6 + 29); at the
 start of every frame the reader takes the last complete buffer and rot. A source line (a row, or a
 column when rotated) is read from the SRAM into a line buffer (block RAM, two lines, the two
 clocks) while the line before is shown: line 0 three output lines before the picture, line n+1 at
 the first output line of n. The requests cross to clk with a toggle (the line and the buffers held
 stable meanwhile); the buffer numbers cross both ways as two agreeing samples (they change once a
 frame).

 hs / vs / de are positive (the top inverts the syncs), rgb is 8:8:8.
*/

module lynx_fb (
	input  wire        clk,
	input  wire [13:0] pixel_addr,
	input  wire [11:0] pixel_data,
	input  wire        pixel_we,

	output reg  [20:0] MA = 21'd0,
	inout  wire [15:0] MD,
	output reg  [1:0]  MWR_N = 2'b11,
	output reg  [1:0]  MRD_N = 2'b11,

	input  wire        clk_65,
	input  wire [1:0]  rot,            // clk_65 domain (static: synchronised by the top)
	output reg  [23:0] rgb = 24'd0,
	output reg         hs = 1'b0,
	output reg         vs = 1'b0,
	output reg         de = 1'b0
);

// ================================================================== write side (clk)

// pixel FIFO: { last, addr, data }
reg [26:0] fifo [0:7];
reg [2:0]  f_wp = 3'd0, f_rp = 3'd0;
reg [3:0]  f_n = 4'd0;
wire       f_take;

reg [1:0] wbuf = 2'd0;
reg [1:0] last = 2'd0;
reg       have = 1'b0;                 // a complete frame exists

// the reader's buffer, from clk_65 (two agreeing samples)
reg [1:0] rd_s1 = 2'd0, rd_s2 = 2'd0, rd_cur = 2'd0;
wire [1:0] rbuf_65;

// line requests from clk_65 (the toggle and the line / buffers / orientation it asks for)
wire       req_t_65;
wire [7:0] req_line_65;
wire       req_lbuf_65;
wire [1:0] req_fbuf_65;
wire [1:0] req_rot_65;

// the SRAM controller
localparam S_IDLE = 3'd0, S_W1 = 3'd1, S_W2 = 3'd2, S_W3 = 3'd3, S_R1 = 3'd4;
reg [2:0]  st = S_IDLE;
reg        md_oe = 1'b0;
reg [15:0] md_out = 16'd0;
assign MD = md_oe ? md_out : 16'bzzzzzzzzzzzzzzzz;
reg        w_last = 1'b0;              // the word being written is the last pixel of a frame

wire [26:0] f_head = fifo[f_rp];
assign f_take = st == S_IDLE && f_n != 4'd0;

always @(posedge clk) begin
	rd_s1 <= rbuf_65;
	rd_s2 <= rd_s1;
	if (rd_s1 == rd_s2) rd_cur <= rd_s2;

	if (pixel_we) begin
		fifo[f_wp] <= { pixel_addr == 14'd16319, pixel_addr, pixel_data };
		f_wp <= f_wp + 3'd1;
	end
	if (f_take) f_rp <= f_rp + 3'd1;
	f_n <= f_n + (pixel_we ? 4'd1 : 4'd0) - (f_take ? 4'd1 : 4'd0);

	// a frame is complete when its last pixel is in the SRAM
	if (st == S_W3 && w_last) begin
		last <= wbuf;
		have <= 1'b1;
		if (wbuf != rd_cur)
			wbuf <= 2'd3 - wbuf - rd_cur;
		else
			wbuf <= wbuf == 2'd2 ? 2'd0 : wbuf + 2'd1;
	end
end

// ------------------------------------------------------------------ line requests, SRAM

reg [2:0]  req_s = 3'd0;
reg        job = 1'b0;
reg [13:0] job_a = 14'd0;              // the source address of the next read
reg [7:0]  job_x = 8'd0, job_n = 8'd160;
reg [1:0]  job_rot = 2'd0;
reg        job_lbuf = 1'b0;
reg [1:0]  job_fbuf = 2'd0;

// line buffer write port
reg        lb_we = 1'b0;
reg [8:0]  lb_wa = 9'd0;
reg [11:0] lb_wd = 12'd0;
reg [7:0]  rd_x = 8'd0, rd_x_d = 8'd0;
reg        rd_lbuf = 1'b0, rd_lbuf_d = 1'b0;
reg        lb_rd_pend = 1'b0;

// line * 160 for rot 0
wire [13:0] row160 = { req_line_65[6:0], 7'd0 } + { 1'b0, req_line_65, 5'd0 };

always @(posedge clk) begin
	req_s <= { req_s[1:0], req_t_65 };
	if (req_s[2] != req_s[1]) begin
		job <= 1'b1;
		job_lbuf <= req_lbuf_65;
		job_fbuf <= req_fbuf_65;
		job_rot <= req_rot_65;
		job_x <= 8'd0;
		case (req_rot_65)
		2'd1: begin job_a <= 14'd16160 + { 6'd0, req_line_65 }; job_n <= 8'd102; end   // (101, line), up
		2'd2: begin job_a <= 14'd159 - { 6'd0, req_line_65 }; job_n <= 8'd102; end     // (0, 159 - line), down
		default: begin job_a <= row160; job_n <= 8'd160; end
		endcase
	end

	lb_we <= 1'b0;
	case (st)
	S_IDLE:
		if (f_n != 4'd0) begin
			MRD_N <= 2'b11;
			MA <= { 5'd0, wbuf, f_head[25:12] };
			md_out <= { 4'd0, f_head[11:0] };
			w_last <= f_head[26];
			st <= S_W1;
		end
		else if (job) begin
			MRD_N <= 2'b00;
			MA <= { 5'd0, job_fbuf, job_a };
			rd_x <= job_x;
			rd_lbuf <= job_lbuf;
			if (job_x + 8'd1 >= job_n) job <= 1'b0;
			job_x <= job_x + 8'd1;
			job_a <= job_rot == 2'd1 ? job_a - 14'd160 : job_rot == 2'd2 ? job_a + 14'd160 : job_a + 14'd1;
			st <= S_R1;
		end
		else
			MRD_N <= 2'b11;
	S_W1: begin
		md_oe <= 1'b1;
		MWR_N <= 2'b00;
		st <= S_W2;
	end
	S_W2: begin
		MWR_N <= 2'b11;
		st <= S_W3;
	end
	S_W3: begin
		md_oe <= 1'b0;
		w_last <= 1'b0;
		st <= S_IDLE;
	end
	S_R1:
		// the second clock of the read: MD is taken at the next edge
		st <= S_IDLE;
	default: st <= S_IDLE;
	endcase

	// the read data: the address was set two edges ago (S_IDLE -> S_R1 -> here)
	lb_rd_pend <= st == S_R1;
	if (lb_rd_pend) begin
		lb_we <= 1'b1;
		lb_wa <= { rd_lbuf_d, rd_x_d };
		lb_wd <= MD[11:0];
	end
	rd_x_d <= rd_x;
	rd_lbuf_d <= rd_lbuf;
end

// ================================================================== line buffer

wire [11:0] lb_q;
reg  [8:0]  lb_ra = 9'd0;
kg_sdpram #(.DW(12), .AW(9)) line_buf (
	.clka(clk),
	.wea(lb_we),
	.addra(lb_wa),
	.dina(lb_wd),
	.clkb(clk_65),
	.enb(1'b1),
	.addrb(lb_ra),
	.doutb(lb_q)
);

// ================================================================== read side (clk_65)

localparam H_TOTAL = 11'd1344, H_SYNC0 = 11'd1048, H_SYNC1 = 11'd1184;
localparam V_TOTAL = 10'd806,  V_SYNC0 = 10'd771,  V_SYNC1 = 10'd777;

reg [10:0] hc = 11'd0;
reg [9:0]  vc = 10'd0;

// the frame of the writer, two agreeing samples
wire [2:0] pub = { have, last };
reg  [2:0] pub_s1 = 3'd0, pub_s2 = 3'd0, pub_cur = 3'd0;
reg  [1:0] rbuf = 2'd0;
reg        rhave = 1'b0;
reg  [1:0] rrot = 2'd0;
assign rbuf_65 = rbuf;

// the geometry of the frame: x0 / width of the picture, the first output line, s - 1, source lines
reg [10:0] X0 = 11'd32, XW = 11'd960;
reg [9:0]  vc_req0 = 10'd75, vc_start = 10'd77;
reg [2:0]  slast = 3'd5;
reg [7:0]  rh = 8'd102;

// line requests
reg        req_t = 1'b0;
reg [7:0]  req_line = 8'd0;
reg        req_lbuf = 1'b0;
assign req_t_65 = req_t;
assign req_line_65 = req_line;
assign req_lbuf_65 = req_lbuf;
assign req_fbuf_65 = rbuf;
assign req_rot_65 = rrot;

// vertical position in the picture
reg        in_img = 1'b0;
reg [7:0]  sy = 8'd0;
reg [2:0]  sub = 3'd0;

// horizontal: a source pixel per s output pixels
reg [2:0]  subx = 3'd0;
reg [7:0]  sx = 8'd0;

// pipeline: stage 1 = the line buffer address, stage 2 = its data
reg p1_de = 1'b0, p1_hs = 1'b0, p1_vs = 1'b0, p1_pic = 1'b0;
reg p2_de = 1'b0, p2_hs = 1'b0, p2_vs = 1'b0, p2_pic = 1'b0;

always @(posedge clk_65) begin
	pub_s1 <= pub;
	pub_s2 <= pub_s1;
	if (pub_s1 == pub_s2) pub_cur <= pub_s2;

	// counters
	if (hc == H_TOTAL - 11'd1) begin
		hc <= 11'd0;
		vc <= vc == V_TOTAL - 10'd1 ? 10'd0 : vc + 10'd1;
	end
	else
		hc <= hc + 11'd1;

	// the start of a frame: the last complete buffer, the orientation
	if (hc == 11'd0 && vc == V_SYNC1) begin
		rhave <= pub_cur[2];
		rbuf  <= pub_cur[1:0];
		rrot  <= rot == 2'd3 ? 2'd0 : rot;
		if (rot == 2'd1 || rot == 2'd2) begin
			// 102 x 160 x 4 = 408 x 640: x 308, lines 64..703
			X0 <= 11'd308; XW <= 11'd408; slast <= 3'd3; rh <= 8'd160;
			vc_req0 <= 10'd61; vc_start <= 10'd63;
		end
		else begin
			// 160 x 102 x 6 = 960 x 612: x 32, lines 78..689
			X0 <= 11'd32; XW <= 11'd960; slast <= 3'd5; rh <= 8'd102;
			vc_req0 <= 10'd75; vc_start <= 10'd77;
		end
	end

	// lines: at the end of the line before (hc = H_SYNC0, the picture of the line is out)
	if (hc == H_SYNC0) begin
		if (vc == vc_req0) begin
			// three lines ahead: source line 0
			req_line <= 8'd0;
			req_lbuf <= 1'b0;
			req_t <= ~req_t;
		end
		if (vc == vc_start) begin
			// the next line is the first of the picture; line 1 into the other buffer
			in_img <= 1'b1;
			sy <= 8'd0;
			sub <= 3'd0;
			req_line <= 8'd1;
			req_lbuf <= 1'b1;
			req_t <= ~req_t;
		end
		else if (in_img) begin
			if (sub == slast) begin
				sub <= 3'd0;
				if (sy + 8'd1 == rh)
					in_img <= 1'b0;
				else begin
					sy <= sy + 8'd1;
					if (sy + 8'd2 < rh) begin
						req_line <= sy + 8'd2;
						req_lbuf <= sy[0];       // = (sy + 2) & 1
						req_t <= ~req_t;
					end
				end
			end
			else
				sub <= sub + 3'd1;
		end
	end

	// stage 1: the address of the source pixel
	if (hc == X0 - 11'd1) begin
		subx <= 3'd0;
		sx <= 8'd0;
	end
	else if (hc >= X0 && hc < X0 + XW) begin
		if (subx == slast) begin
			subx <= 3'd0;
			sx <= sx + 8'd1;
		end
		else
			subx <= subx + 3'd1;
	end
	lb_ra <= { sy[0], sx };
	p1_de <= hc < 11'd1024 && vc < 10'd768;
	p1_hs <= hc >= H_SYNC0 && hc < H_SYNC1;
	p1_vs <= vc >= V_SYNC0 && vc < V_SYNC1;
	p1_pic <= rhave && in_img && hc >= X0 && hc < X0 + XW;

	// stage 2: the pixel (lb_q is the data of lb_ra of the clock before)
	p2_de <= p1_de;
	p2_hs <= p1_hs;
	p2_vs <= p1_vs;
	p2_pic <= p1_pic;

	de <= p2_de;
	hs <= p2_hs;
	vs <= p2_vs;
	rgb <= p2_pic ? { lb_q[11:8], lb_q[11:8], lb_q[7:4], lb_q[7:4], lb_q[3:0], lb_q[3:0] } : 24'd0;
end

endmodule
