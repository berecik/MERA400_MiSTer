// Simulation top: the machine with its terminal and keyboard, without the MiSTer frame.
module sim_top
(
	input         clk,
	input         reset,
	input  [10:0] ps2_key,
	input         wheel_stb, input signed [7:0] wheel,
	input         load_begin, load_end, boot,
	input  [16:0] ext_addr, input [15:0] ext_din, input ext_we,
	input         local_echo,
	input         mx16,           // MX-16: CPU changes, MEGA memory, MULTIX with the Winchester disk
	input  [11:0] prom_addr, input [15:0] prom_din, input prom_we,
	input         clock_en, input [39:0] rtc_time, input rtc_set, input [7:0] cprom_addr, cprom_din, input cprom_we,
	input         hd_ready, output [31:0] hd_lba, output hd_rd, hd_wr, input hd_ack,
	input   [8:0] hd_buff_addr, input [7:0] hd_buff_dout, output [7:0] hd_buff_din, input hd_buff_wr,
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
	// with fsd_en the floppies go through rtl/floppy_sd.sv (the SD card side) and not through the ports above
	input         fsd_en,
	input   [3:0] fsd_mounted, input [63:0] fsd_size,
	output [31:0] fsd_lba, output [3:0] fsd_rd, fsd_wr, input [3:0] fsd_ack,
	input   [8:0] fsd_buff_addr, input [7:0] fsd_buff_dout, output [7:0] fsd_buff_din, input fsd_buff_wr,
	output  [7:0] tx_data, output tx_stb
);
	wire  [3:0] kb_fn, kb_rotary;
	wire        kb_fn_v, kb_fn_trig, kb_keys_trig, kb_rotary_trig, kb_stb, focus, tx_done, bell, t_stb, t_done;
	wire  [7:0] t_data;
	echo echo
	(
		.clk(clk), .reset(reset), .en(local_echo),
		.m_data(tx_data), .m_stb(tx_stb), .m_done(tx_done), .k_data(kb_char), .k_stb(kb_stb),
		.t_data(t_data), .t_stb(t_stb), .t_done(t_done)
	);
	wire [15:0] kb_keys;
	wire  [7:0] kb_char;
	wire [0:3]  rotary_pos;
	wire  [3:0] fn, rotary;
	wire        fn_v, fn_trig, keys_trig, rotary_trig, work, stopped;
	wire [15:0] keys;
	wire [0:15] keys_pos;
	panel_seq panel_seq
	(
		.clk(clk), .reset(reset), .load_begin(load_begin), .load_end(load_end), .autostart(1'b1), .clock_on(1'b0), .mx16(mx16),
		.boot(boot), .boot_ic({6'b101000, 2'b00, 3'd2, 4'd15, 1'b0}), .stopped(stopped),
		.kb_fn(kb_fn), .kb_fn_v(kb_fn_v), .kb_fn_trig(kb_fn_trig), .kb_keys(kb_keys), .kb_keys_trig(kb_keys_trig),
		.kb_rotary(kb_rotary), .kb_rotary_trig(kb_rotary_trig),
		.fn(fn), .fn_v(fn_v), .fn_trig(fn_trig), .keys(keys), .keys_trig(keys_trig),
		.rotary(rotary), .rotary_trig(rotary_trig), .work(work)
	);
	wire signed [7:0] scroll;
	wire scroll_stb, scroll_home, help;
	wire [15:0] mon_addr, mon_data;
	wire [3:0] mon_idx;
	keyboard keyboard
	(
		.clk(clk), .reset(reset), .ps2_key(ps2_key),
		.wheel_stb(wheel_stb), .wheel(wheel), .mon_addr(mon_addr), .help(help), .scroll(scroll), .scroll_stb(scroll_stb), .scroll_home(scroll_home), .ch_out(kb_char), .char_stb(kb_stb), .focus(focus),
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
		.clock_en(clock_en), .rtc({rtc_set, 24'd0, rtc_time}), .cprom_addr(cprom_addr), .cprom_din(cprom_din), .cprom_we(cprom_we),
		.term_tx_data(tx_data), .term_tx_stb(tx_stb), .term_tx_done(tx_done),
		.term_rx_data(kb_char), .term_rx_stb(kb_stb),
		.s_rd(s_rd), .s_wr(s_wr), .s_prep(s_prep), .s_drive(s_drive), .s_lsn(s_lsn), .s_done(fsd_en ? q_done : s_done), .s_err(fsd_en ? q_err : s_err),
		.b_addr(b_addr), .b_we(b_we), .b_wdata(b_wdata), .b_rdata(fsd_en ? q_rdata : b_rdata), .motor(),
		.ext_addr(ext_we ? {4'd0, ext_addr} : {5'd0, mon_addr + mon_idx}), .ext_din(ext_din), .ext_we(ext_we), .ext_dout(mon_data),
		.elwro_cnt(mx16 ? 3'd1 : 3'd2), .mega_en(mx16), .cpu_mod(mx16), .multix_en(mx16), .multix_fast(1'b0),
		.prom_addr(prom_addr), .prom_din(prom_din), .prom_we(prom_we),
		.hd_ready(hd_ready), .hd_line(5'd28), .hd_lba(hd_lba), .hd_rd(hd_rd), .hd_wr(hd_wr), .hd_ack(hd_ack),
		.hd_buff_addr(hd_buff_addr), .hd_buff_dout(hd_buff_dout), .hd_buff_din(hd_buff_din), .hd_buff_wr(hd_buff_wr), .hd_busy()
	);
	terminal #(.CLK_HZ(50_000_000)) terminal
	(
		.clk(clk), .reset(reset), .tx_data(t_data), .tx_stb(t_stb), .tx_done(t_done), .speed(speed), .bell(bell),
		.leds(leds), .keys(keys_pos), .indicators(indicators), .rotary(rotary_pos), .focus(focus), .help(help), .mon_addr(mon_addr), .mon_idx(mon_idx), .mon_data(mon_data),
		.scroll(scroll), .scroll_stb(scroll_stb), .scroll_home(scroll_home),
		.colour(colour), .ce_pix(ce_pix), .r(r), .g(g), .b(b), .hsync(hsync), .vsync(vsync), .hblank(hblank), .vblank(vblank)
	);

	wire       q_done;
	wire [1:0] q_err;
	wire [7:0] q_rdata;
	floppy_sd floppy_sd
	(
		.clk(clk),
		.s_rd(s_rd & fsd_en), .s_wr(s_wr & fsd_en), .s_prep(s_prep & fsd_en), .s_drive(s_drive), .s_lsn(s_lsn), .s_done(q_done), .s_err(q_err),
		.b_addr(b_addr), .b_we(b_we), .b_wdata(b_wdata), .b_rdata(q_rdata),
		.img_mounted(fsd_mounted), .img_readonly(1'b0), .img_size(fsd_size),
		.sd_lba(fsd_lba), .sd_rd(fsd_rd), .sd_wr(fsd_wr), .sd_ack(fsd_ack),
		.sd_buff_addr(fsd_buff_addr), .sd_buff_dout(fsd_buff_dout), .sd_buff_din(fsd_buff_din), .sd_buff_wr(fsd_buff_wr),
		.busy()
	);
endmodule
