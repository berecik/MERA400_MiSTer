// Simulation top: the machine with its terminal and keyboard, without the MiSTer frame.
module sim_top
(
	input         clk,
	input         reset,
	input  [10:0] ps2_key,
	input         load_begin, load_end, boot,
	input  [16:0] ext_addr, input [15:0] ext_din, input ext_we,
	input   [1:0] speed, colour,
	input   [2:0] term_dev,
	input   [7:0] mem_delay,
	output        ce_pix, hsync, vsync, hblank, vblank,
	output  [7:0] r, g, b,
	output [0:9]  indicators,
	output [0:15] leds,
	output        s_rd, s_wr, s_prep, output [1:0] s_drive, output [10:0] s_lsn,
	input         s_done, input [1:0] s_err,
	output  [6:0] b_addr, output b_we, output [7:0] b_wdata, input [7:0] b_rdata,
	output  [7:0] tx_data, output tx_stb
);
	wire  [3:0] kb_fn, kb_rotary;
	wire        kb_fn_v, kb_fn_trig, kb_keys_trig, kb_rotary_trig, kb_stb, focus, tx_done, bell;
	wire [15:0] kb_keys;
	wire  [7:0] kb_char;
	wire [0:3]  rotary_pos;
	wire  [3:0] fn, rotary;
	wire        fn_v, fn_trig, keys_trig, rotary_trig, work, stopped;
	wire [15:0] keys;
	wire [0:15] keys_pos;
	panel_seq panel_seq
	(
		.clk(clk), .reset(reset), .load_begin(load_begin), .load_end(load_end), .autostart(1'b1), .clock_on(1'b0),
		.boot(boot), .boot_ic({6'b101000, 2'b00, 3'd2, 4'd15, 1'b0}), .stopped(stopped),
		.kb_fn(kb_fn), .kb_fn_v(kb_fn_v), .kb_fn_trig(kb_fn_trig), .kb_keys(kb_keys), .kb_keys_trig(kb_keys_trig),
		.kb_rotary(kb_rotary), .kb_rotary_trig(kb_rotary_trig),
		.fn(fn), .fn_v(fn_v), .fn_trig(fn_trig), .keys(keys), .keys_trig(keys_trig),
		.rotary(rotary), .rotary_trig(rotary_trig), .work(work)
	);
	keyboard keyboard
	(
		.clk(clk), .reset(reset), .ps2_key(ps2_key), .ch_out(kb_char), .char_stb(kb_stb), .focus(focus),
		.fn(kb_fn), .fn_v(kb_fn_v), .fn_trig(kb_fn_trig), .keys(kb_keys), .keys_trig(kb_keys_trig),
		.rotary(kb_rotary), .rotary_trig(kb_rotary_trig), .keys_cur(keys_pos), .rotary_cur(rotary_pos), .work(work), .mode(indicators[0]), .clock_on(indicators[2])
	);
	mera400 #(.CLK_HZ(50_000_000)) mera400
	(
		.clk(clk),
		.fn(fn), .fn_v(fn_v), .fn_trig(fn_trig),
		.keys(keys), .keys_trig(keys_trig), .rotary(rotary), .rotary_trig(rotary_trig),
		.leds(leds), .indicators(indicators), .rotary_pos(rotary_pos), .keys_pos(keys_pos), .stopped(stopped),
		.mem_delay(mem_delay), .term_dev(term_dev), .flop_dev(3'd2),
		.term_tx_data(tx_data), .term_tx_stb(tx_stb), .term_tx_done(tx_done),
		.term_rx_data(kb_char), .term_rx_stb(kb_stb),
		.s_rd(s_rd), .s_wr(s_wr), .s_prep(s_prep), .s_drive(s_drive), .s_lsn(s_lsn), .s_done(s_done), .s_err(s_err),
		.b_addr(b_addr), .b_we(b_we), .b_wdata(b_wdata), .b_rdata(b_rdata), .motor(),
		.ext_addr(ext_addr), .ext_din(ext_din), .ext_we(ext_we), .ext_dout()
	);
	terminal #(.CLK_HZ(50_000_000)) terminal
	(
		.clk(clk), .reset(reset), .tx_data(tx_data), .tx_stb(tx_stb), .tx_done(tx_done), .speed(speed), .bell(bell),
		.leds(leds), .keys(keys_pos), .indicators(indicators), .rotary(rotary_pos), .focus(focus),
		.colour(colour), .ce_pix(ce_pix), .r(r), .g(g), .b(b), .hsync(hsync), .vsync(vsync), .hblank(hblank), .vblank(vblank)
	);
endmodule
