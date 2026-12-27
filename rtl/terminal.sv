// MERA-400 for MiSTer: operator terminal (80x24 glass teletype that keeps the last 200 lines)
// with a picture of the control panel under it. 640x480 at 60 Hz; the pixel clock is clk/2 (25 MHz).
// License: GPL-2.0 or later.
module terminal #(parameter CLK_HZ = 50_000_000)
(
	input        clk,
	input        reset,

	// characters from the computer
	input  [7:0] tx_data,
	input        tx_stb,
	output reg   tx_done,       // one clock: ready for the next character
	input  [1:0] speed,         // 0: 9600 baud, 1: 2400, 2: 300, 3: as fast as possible
	output reg   bell,          // one clock: BEL received

	// control panel state
	input [15:0] leds,
	input [15:0] keys,
	input  [9:0] indicators,    // MODE, STOP*N, CLOCK, Q, P, MC, IRQ, RUN, WAIT, ALARM (bit 9 first)
	input  [3:0] rotary,
	input        focus,         // keyboard goes to the panel
	input        help,          // show the panel with the list of its keys and the memory monitor (8 rows, 22 of text); without: 5 rows, 25 of text
	// memory monitor: 16 words from mon_addr on
	input [15:0] mon_addr,
	output [3:0] mon_idx,       // word wanted
	input [15:0] mon_data,      // that word, within a few clocks
	input signed [7:0] scroll,  // lines to go back (+) or forward (-) in the kept text
	input        scroll_stb,
	input        scroll_home,   // back to the newest text

	input  [1:0] colour,        // 0 green, 1 amber, 2 white
	output reg   ce_pix,
	output reg [7:0] r, g, b,
	output reg   hsync, vsync, hblank, vblank
);
	// ---- text memory: a ring of 200 rows of 80; the 24 rows of the screen start at "top" ----
	localparam LINES = 200, ROWS = 24, KEPT = LINES - ROWS - 1;
	reg [7:0] text [0:16383];
	reg [13:0] wr_addr; reg [7:0] wr_data; reg wr;
	reg [13:0] rd_addr; reg [7:0] rd_char;
	always @(posedge clk) begin
		if (wr) text[wr_addr] <= wr_data;
		rd_char <= text[rd_addr];
	end

	reg [7:0] top;               // ring row of the first row of the screen
	reg [4:0] row;               // cursor row (on screen)
	reg [6:0] col;
	reg [7:0] hist;              // rows that have left the screen and are still kept
	reg [7:0] back;              // rows the picture is moved back by
	function [13:0] cellpos(input [4:0] scr_row, input [6:0] c, input [7:0] off);
		reg [9:0] rr;
		begin
			rr = scr_row + top + 10'd200 - off;
			if (rr >= 200) rr = rr - 10'd200;
			if (rr >= 200) rr = rr - 10'd200;
			cellpos = rr[7:0] * 14'd80 + c;
		end
	endfunction

	function [13:0] cellpos_d(input [4:0] shown_row, input [6:0] c);     // the same for a row of the picture
		reg [9:0] rr;
		begin
			rr = shown_row + top_d + 10'd200 - back;
			if (rr >= 200) rr = rr - 10'd200;
			if (rr >= 200) rr = rr - 10'd200;
			cellpos_d = rr[7:0] * 14'd80 + c;
		end
	endfunction

	// ---- character writer ------------------------------------------------------------
	localparam W_IDLE = 3'd0, W_CLEAR = 3'd1, W_LINE = 3'd2, W_WAIT = 3'd3, W_INIT = 3'd4;
	reg [2:0] ws = W_INIT;
	reg [13:0] n;
	reg [6:0] ccol;
	reg [19:0] wait_cnt;
	wire [19:0] char_time = speed == 0 ? CLK_HZ / 960 : speed == 1 ? CLK_HZ / 240 : speed == 2 ? CLK_HZ / 30 : 20'd4;
	reg  [6:0] ch;
	reg        done_due;
	reg        pend;
	wire [7:0] up = -scroll;     // lines forward, when scroll is negative

	task newline;
		begin
			if (row != ROWS - 1) row <= row + 1'd1;
			else begin
				top <= (top == LINES - 1) ? 8'd0 : top + 1'd1;
				if (hist != KEPT) hist <= hist + 1'd1;
				if (back != 0 && back != KEPT) back <= back + 1'd1;     // the picture stays where it is
				ccol <= 0; ws <= W_LINE;
			end
		end
	endtask

	always @(posedge clk) begin
		wr <= 0; tx_done <= 0; bell <= 0;
		case (ws)
			W_INIT: begin n <= 0; ws <= W_CLEAR; top <= 0; row <= 0; col <= 0; wait_cnt <= 0; hist <= 0; back <= 0; end
			W_CLEAR: begin
				wr <= 1; wr_addr <= n; wr_data <= 8'h20; n <= n + 1'd1;
				if (n == LINES * 80 - 1) ws <= W_WAIT;
			end
			W_LINE: begin    // blank the new bottom row (top has already moved)
				wr <= 1; wr_addr <= cellpos(ROWS - 1, ccol, 8'd0); wr_data <= 8'h20; ccol <= ccol + 1'd1;
				if (ccol == 79) ws <= W_WAIT;
			end
			W_WAIT: if (wait_cnt) wait_cnt <= wait_cnt - 1'd1; else ws <= W_IDLE;
			W_IDLE: if (pend) begin
				pend <= 0; done_due <= 1;
				wait_cnt <= char_time; ws <= W_WAIT;
				if (ch >= 7'h20 && ch != 7'h7f) begin
					wr <= 1; wr_addr <= cellpos(row, col, 8'd0); wr_data <= {1'b0, ch};
					if (col != 79) col <= col + 1'd1;
					else begin col <= 0; newline; end
				end else case (ch)
					7'h07: bell <= 1;
					7'h08: if (col) col <= col - 1'd1;
					7'h09: col <= (col[6:3] == 9) ? 7'd79 : {col[6:3] + 1'd1, 3'd0};
					7'h0a: newline;
					7'h0c: begin n <= 0; top <= 0; row <= 0; col <= 0; hist <= 0; back <= 0; ws <= W_CLEAR; end
					7'h0d: col <= 0;
					default: ;
				endcase
			end
			default: ws <= W_IDLE;
		endcase
		if (ws == W_WAIT && wait_cnt == 0 && done_due) begin tx_done <= 1; done_due <= 0; end
		if (tx_stb) begin pend <= 1; ch <= tx_data[6:0]; end
		if (scroll_stb && ws != W_INIT) begin
			if (scroll[7]) back <= (back > up) ? back - up : 8'd0;
			else back <= ({1'b0, back} + scroll[6:0] > hist) ? hist : back + scroll[6:0];
		end
		if (scroll_home) back <= 0;
		if (reset) begin ws <= W_INIT; pend <= 0; done_due <= 0; end
	end

	// ---- picture ------------------------------------------------------------------------
	// The picture is 8 pixels late against the counters: the cell under the counters is
	// fetched while the previous one is being shown.
	reg [9:0] hc, vc;
	reg [15:0] panel [0:1023];     // 8 rows of 80
	reg [7:0] font [0:4095];
	initial begin
		$readmemh("rtl/panel.hex", panel);
		$readmemh("rtl/font.hex", font);
	end

	// The text is cut or grows at the top: with the small panel the newest kept row is shown above the
	// 24 rows of the screen, with the large one the first two rows of the screen are hidden.
	reg        help_f;                               // help, taken at the start of a picture
	wire [4:0] trows = help_f ? 5'd22 : 5'd25;
	wire [4:0] trow = vc[8:4];                       // rows of text, then the panel
	wire       in_text  = trow < trows;
	wire       in_panel = trow >= trows && vc < 480;
	wire [6:0] tcol = hc[9:3];
	wire [9:0] prow = (trow - trows) * 10'd80 + tcol;
	wire [7:0] top_d = help_f ? ((top >= LINES - 2) ? top - 8'd198 : top + 8'd2)      // ring row of the first row shown
	                          : ((top == 0) ? 8'd199 : top - 8'd1);
	wire [4:0] cur_row = help_f ? row - 5'd2 : row + 5'd1;     // where the cursor row is shown (wraps out of sight if hidden)
	assign mon_idx = pcell[3:0];
	wire [15:0] mon_word = pcell[15:12] == 4'd13 ? mon_addr + pcell[7:0] : mon_data;
	wire  [3:0] mon_dig = pcell[9:8] == 0 ? mon_word[15:12] : pcell[9:8] == 1 ? mon_word[11:8] : pcell[9:8] == 2 ? mon_word[7:4] : mon_word[3:0];
	wire  [7:0] mon_chr = mon_dig < 10 ? 8'h30 + mon_dig : 8'h37 + mon_dig;

	reg [15:0] pcell;
	reg [11:0] faddr;
	reg  [7:0] glyph, shift;
	reg  [3:0] kind, kind_d, idx, idx_d;
	reg        cur, cur_d, text_d, panel_d, vis_d;
	reg [24:0] blink;
	reg        text_s, panel_s, lit;
	reg  [3:0] kind_s;

	always @(posedge clk) begin
		ce_pix <= ~ce_pix;
		blink <= blink + 1'd1;
		rd_addr <= cellpos_d(trow, tcol);
		if (vc == 500) help_f <= help;
		pcell <= panel[prow];
		glyph <= font[faddr];

		if (ce_pix) begin
			hc <= hc + 1'd1;
			if (hc == 799) begin
				hc <= 0;
				vc <= (vc == 524) ? 10'd0 : vc + 1'd1;
			end

			case (hc[2:0])
				3'd5: begin     // cell contents are known: pick the glyph
					kind <= in_panel ? pcell[15:12] : 4'd0;
					idx  <= pcell[11:8];
					cur  <= in_text && {3'd0, trow} == cur_row + back && tcol == col;
					faddr <= {!in_panel ? rd_char : (pcell[15:12] == 4'd12 || pcell[15:12] == 4'd13) ? mon_chr : pcell[7:0], vc[3:0]};
				end
				3'd7: begin
					shift <= glyph; kind_s <= kind; text_s <= in_text && hc < 640; panel_s <= in_panel && hc < 640;
					cur_d <= cur & blink[24];
					case (kind)
						4'd2: lit <= leds[4'd15 - idx];
						4'd3: lit <= keys[4'd15 - idx];
						4'd4: lit <= indicators[4'd9 - idx];
						4'd5: lit <= rotary == idx || (idx == 14 && rotary == 15);
						4'd6: lit <= focus;
						4'd7: lit <= ~focus;
						4'd10: lit <= back != 0;      // the picture is moved back
						4'd11: lit <= help_f;         // text that is shown with the help only
						default: lit <= 0;
					endcase
				end
				default: ;
			endcase
			if (hc[2:0] != 3'd7) shift <= {shift[6:0], 1'b0};

			hblank <= ~(hc >= 8 && hc < 648);
			vblank <= vc >= 480;
			hsync  <= hc >= 664 && hc < 760;
			vsync  <= vc >= 490 && vc < 492;

			{r, g, b} <= 24'h000000;
			if (text_s) begin
				if (shift[7] ^ cur_d) {r, g, b} <= colour == 0 ? 24'h33ff66 : colour == 1 ? 24'hffb000 : 24'he0e0e0;
			end else if (panel_s) begin
				{r, g, b} <= 24'h202428;
				case (kind_s)
					4'd0: if (shift[7]) {r, g, b} <= 24'ha0a8b0;
					4'd1: if (shift[7]) {r, g, b} <= 24'hffffff;
					4'd11: if (shift[7] && lit) {r, g, b} <= 24'ha0a8b0;
					4'd12: if (shift[7]) {r, g, b} <= 24'hffffff;
					4'd13: if (shift[7]) {r, g, b} <= 24'ha0a8b0;
					4'd2, 4'd4: if (shift[7]) {r, g, b} <= lit ? 24'hff2810 : 24'h501008;
					4'd3: if (shift[7]) {r, g, b} <= lit ? 24'hffc020 : 24'h503808;
					default: {r, g, b} <= (shift[7] ^ lit) ? 24'hffffff : 24'h202428;
				endcase
			end
		end
	end
endmodule
