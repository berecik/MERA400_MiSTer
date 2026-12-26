// MERA-400 for MiSTer: main memory, Elwro-like (32k-word modules, software-configured
// page map), kept in FPGA block RAM. License: GPL-2.0 or later.
// The access sequence follows mem_elwro_sram.v of mera400f (J. Filipowicz).
module mem #(parameter MODULES = 2)   // 1, 2 or 4 modules of 32k words
(
	input         clk,
	input         reset,       // interface CL
	output        reset_hold,  // keeps CL up while the page map is being cleared
	input  [0:3]  nb,
	input  [0:15] ad,
	input  [0:15] rdt,
	output [0:15] ddt,
	input         w, r, s,
	output        ok,
	input  [7:0]  delay,       // extra clocks before OK (slows the machine down)

	// second port: program loading from the HPS and the debugger
	input  [16:0] b_addr,
	input  [15:0] b_din,
	input         b_we,
	output reg [15:0] b_dout
);
	localparam AW = 12 + $clog2(8 * MODULES);

	// ---- page map ------------------------------------------------------------------
	// As in the Elwro modules, every 4k-word frame has a register (RAL) with the logical
	// page (block, page) it answers to; "OU r, n" with n[15]=1 writes it:
	// r = page[0:3], block[12:15];  n = frame[8:10], module[11:14].
	// Frames 0 and 1 of module 0 are wired to pages 0 and 1 of block 0.
	// The lowest matching frame answers (the same rule as in the em400 emulator).
	localparam FRAMES = 8 * MODULES;
	localparam FW = $clog2(FRAMES);

	reg  [7:0] ral [FRAMES];
	wire [7:0] page      = {nb, ad[0:3]};
	wire [7:0] cfg_page  = {rdt[12:15], rdt[0:3]};
	wire [3:0] cfg_mod   = ad[11:14];
	wire [FW-1:0] cfg_frame = FW'({cfg_mod, ad[8:10]});
	wire cfg     = s & ad[15];
	wire cfg_ok  = cfg && cfg_mod < MODULES && cfg_frame >= 2;

	reg [FW-1:0] hit; reg found;
	always @* begin
		hit = 0; found = 0;
		for (int i = FRAMES - 1; i >= 0; i--) if (ral[i] == page) begin hit = i[FW-1:0]; found = 1; end
	end

	reg [FW-1:0] frame; reg pvalid;
	reg [3:0] clr = 0;
	assign reset_hold = clr != 0;
	reg cfg_d;
	always @(posedge clk) begin
		frame <= hit; pvalid <= found;
		cfg_d <= cfg;
		if (cfg_ok & ~cfg_d) ral[cfg_frame] <= cfg_page;
		if (clr) clr <= clr - 1'd1;
		if (reset & ~reset_hold) clr <= 4'd8;
		if (reset | reset_hold) begin
			for (int i = 0; i < FRAMES; i++) ral[i] <= 8'd0;
			ral[1] <= 8'd1;
		end
	end
	wire cfgok = cfg_ok & cfg_d;

	localparam IDLE = 3'd0, MAP = 3'd1, RD = 3'd2, DLY = 3'd3, OK1 = 3'd4, OK2 = 3'd5;
	reg [2:0] state = IDLE;
	reg [7:0] cnt;
	wire rw = r | w;

	always @(posedge clk) begin
		case (state)
			IDLE: if (rw) state <= MAP;
			MAP:  begin cnt <= delay; state <= pvalid ? RD : IDLE; end
			RD:   state <= DLY;
			DLY:  if (!cnt) state <= OK1; else cnt <= cnt - 1'd1;
			OK1:  state <= OK2;
			OK2:  if (~rw) state <= IDLE;
			default: state <= IDLE;
		endcase
		if (~rw) state <= IDLE;
	end

	wire [AW-1:0] a_addr = {frame, ad[4:15]};
	wire a_we = w & (state == OK1);

	wire [15:0] a_dout;
	wire [15:0] b_q;
	dpram #(.AW(AW), .DW(16)) RAM
	(
		.clk(clk),
		.a_addr(a_addr), .a_din(rdt), .a_we(a_we), .a_dout(a_dout),
		.b_addr(b_addr[AW-1:0]), .b_din(b_din), .b_we(b_we), .b_dout(b_q)
	);
	always @* b_dout = b_q;

	wire rwok = rw & (state == OK1 || state == OK2);
	assign ok  = rwok | cfgok;
	assign ddt = (r & rwok) ? a_dout : 16'h0000;
endmodule
