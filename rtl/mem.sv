// MERA-400 for MiSTer: main memory in FPGA block RAM.
//  - Elwro-like modules of 32k words, with a register per 4k-word frame holding the page it answers to;
//  - Amepol MEGA modules of 64k words (the memory of the MX-16), with a 256-entry page map,
//    a 4k-word PROM shown as page 15 of block 0, and the "configuration done" latch.
// Behaviour follows mem/elwro.c and mem/mega.c of the em400 emulator; the access sequence follows
// mem_elwro_sram.v of mera400f (both by Jakub Filipowicz). License: GPL-2.0 or later.
//
// Configuration: "OU r, n" with n[15]=1.  r = page[0:3], block[12:15].
//   Elwro: n = frame[8:10], module[11:14]
//   MEGA:  n = frame[7:10], module[11:14], n[6]=1, n[5] free the page, n[2] show PROM, n[1] hide PROM,
//          n[0] configuration done
module mem #(
	parameter ELWRO_MODULES = 2,   // Elwro modules built in (32k words each)
	parameter MEGA_MODULES  = 2    // MEGA modules built in (64k words each), numbered from 15 down
)(
	input         clk,
	input         reset,       // interface CL (CLEAR key or MCL instruction)
	input         clear_key,   // CLEAR key only: the long reset that MEGA takes notice of
	output        reset_hold,  // keeps CL up while the Elwro page registers are being cleared
	input   [2:0] elwro_cnt,   // Elwro modules switched on (1..ELWRO_MODULES)
	input         mega_en,     // MEGA switched on

	input  [0:3]  nb,
	input  [0:15] ad,
	input  [0:15] rdt,
	output [0:15] ddt,
	input         w, r, s,
	output        ok,
	input  [7:0]  delay,       // extra clocks before OK (slows the machine down)

	// MEGA PROM contents (written from outside)
	input  [11:0] prom_addr,
	input  [15:0] prom_din,
	input         prom_we,

	// second port: program loading from the HPS and the debugger; address 0 = Elwro module 0
	input  [20:0] b_addr,
	input  [15:0] b_din,
	input         b_we,
	output [15:0] b_dout
);
	localparam ES     = (ELWRO_MODULES + 1) / 2;              // 64k-word slots taken by Elwro modules
	localparam SLOTS  = ES + MEGA_MODULES;
	localparam AW     = 16 + $clog2(SLOTS);
	localparam FRAMES = 8 * ELWRO_MODULES;
	localparam FW     = $clog2(FRAMES);
	localparam [4:0] MEGA_FIRST = 5'd16 - 5'(MEGA_MODULES);

	wire [7:0] page = {nb, ad[0:3]};

	// ---- configuration commands -------------------------------------------------------
	wire [7:0] cfg_page  = {rdt[12:15], rdt[0:3]};
	wire [3:0] cfg_mod   = ad[11:14];
	wire       cfg       = s & ad[15];
	wire       cfg_mega  = cfg & mega_en & ad[6];
	wire [FW-1:0] cfg_frame = FW'({cfg_mod, ad[8:10]});
	wire       cfg_elwro = cfg & ~cfg_mega && {1'b0, cfg_mod} < {2'b0, elwro_cnt} && cfg_mod < ELWRO_MODULES
	                       && !(cfg_mod == 0 && ad[8:10] < 3'd2);
	wire       cfg_ok    = cfg_mega | cfg_elwro;

	// ---- Elwro page registers ---------------------------------------------------------
	// The lowest matching frame answers (the same rule as in em400).
	reg [7:0] ral [FRAMES];
	reg [FW-1:0] e_hit; reg e_found;
	always @* begin
		e_hit = 0; e_found = 0;
		for (int i = FRAMES - 1; i >= 0; i--) if (ral[i] == page) begin e_hit = i[FW-1:0]; e_found = 1; end
	end

	// ---- MEGA page map ------------------------------------------------------------------
	reg [8:0] mmap [256];            // {allocated, module, frame}
	reg       prom_hidden = 0, alloc_done = 0;
	initial for (int i = 0; i < 256; i++) mmap[i] = 9'd0;
	wire [8:0] m_entry = mmap[page];
	wire [4:0] m_slot  = {1'b0, m_entry[7:4]} - MEGA_FIRST + 5'(ES);

	localparam S_NONE = 2'd0, S_RAM = 2'd1, S_PROM = 2'd2, S_FFFF = 2'd3;
	reg [1:0]    src;
	reg [AW-1:0] phys;
	always @(posedge clk) begin
		src <= S_NONE;
		phys <= AW'({e_hit, ad[4:15]});
		if (e_found) src <= S_RAM;
		else if (mega_en) begin
			if (page == 8'h0F && !prom_hidden) src <= S_PROM;
			else if (alloc_done && m_entry[8]) begin
				src  <= ({1'b0, m_entry[7:4]} >= MEGA_FIRST) ? S_RAM : S_FFFF;   // a module that is not there reads as ones
				phys <= AW'({m_slot, m_entry[3:0], ad[4:15]});
			end
		end
	end

	reg [3:0] clr = 0;
	assign reset_hold = clr != 0;
	reg cfg_d;
	always @(posedge clk) begin
		cfg_d <= cfg;
		if (cfg & ~cfg_d) begin
			if (cfg_mega) begin
				prom_hidden <= (~prom_hidden & ad[1]) | (prom_hidden & ~ad[2]);
				mmap[cfg_page] <= ad[5] ? 9'd0 : {1'b1, cfg_mod, ad[7:10]};
				if (ad[0]) alloc_done <= 1;
			end
			else if (cfg_elwro) ral[cfg_frame] <= cfg_page;
		end
		if (clr) clr <= clr - 1'd1;
		if (reset & ~reset_hold) clr <= 4'd8;
		if (reset | reset_hold) begin
			for (int i = 0; i < FRAMES; i++) ral[i] <= 8'd0;
			ral[1] <= 8'd1;
		end
		if (clear_key) begin alloc_done <= 0; prom_hidden <= 0; end
	end
	wire cfgok = cfg_ok & cfg_d;

	// ---- access sequence ------------------------------------------------------------------
	localparam IDLE = 3'd0, MAP = 3'd1, RD = 3'd2, DLY = 3'd3, OK1 = 3'd4, OK2 = 3'd5;
	reg [2:0] state = IDLE;
	reg [7:0] cnt;
	wire rw = r | w;

	wire [15:0] a_dout;
	reg  [15:0] prom [4096];
	reg  [15:0] prom_q, q;
	always @(posedge clk) begin
		if (prom_we) prom[prom_addr] <= prom_din;
		prom_q <= prom[ad[4:15]];
	end

	always @(posedge clk) begin
		case (state)
			IDLE: if (rw) state <= MAP;
			MAP:  begin cnt <= delay; state <= (src != S_NONE) ? RD : IDLE; end
			RD:   state <= DLY;
			DLY:  begin
				q <= src == S_RAM ? a_dout : src == S_PROM ? prom_q : 16'hffff;
				if (!cnt) state <= OK1; else cnt <= cnt - 1'd1;
			end
			OK1:  state <= OK2;
			OK2:  if (~rw) state <= IDLE;
			default: state <= IDLE;
		endcase
		if (~rw) state <= IDLE;
	end

	wire a_we = w & (state == OK1) & (src == S_RAM);

	dpram #(.AW(AW), .DW(16), .NW(SLOTS << 16)) RAM
	(
		.clk(clk),
		.a_addr(phys), .a_din(rdt), .a_we(a_we), .a_dout(a_dout),
		.b_addr(b_addr[AW-1:0]), .b_din(b_din), .b_we(b_we), .b_dout(b_dout)
	);

	wire rwok = rw & (state == OK1 || state == OK2);
	assign ok  = rwok | cfgok;
	assign ddt = (r & rwok) ? q : 16'h0000;
endmodule
