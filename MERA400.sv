// MERA-400 for MiSTer FPGA. License: GPL-2.0 or later.
// The CPU is mera400f by Jakub Filipowicz (rtl/mera400f); the frame in sys/ is the MiSTer one.
module emu
(
	`include "sys/emu_ports.vh"
);
assign ADC_BUS  = 'Z;
assign USER_OUT = '1;
assign {UART_RTS, UART_TXD, UART_DTR} = 0;
assign {SD_SCK, SD_MOSI, SD_CS} = 'Z;
assign {SDRAM_DQ, SDRAM_A, SDRAM_BA, SDRAM_CLK, SDRAM_CKE, SDRAM_DQML, SDRAM_DQMH, SDRAM_nWE, SDRAM_nCAS, SDRAM_nRAS, SDRAM_nCS} = 'Z;
assign {DDRAM_CLK, DDRAM_BURSTCNT, DDRAM_ADDR, DDRAM_DIN, DDRAM_BE, DDRAM_RD, DDRAM_WE} = '0;
assign {VGA_F1, VGA_SCALER, VGA_DISABLE, HDMI_FREEZE, HDMI_BLACKOUT, HDMI_BOB_DEINT} = '0;
assign {LED_POWER, BUTTONS} = '0;
assign LED_DISK = {1'b1, fd_busy | hd_busy};
assign LED_USER = indicators[2];      // RUN
assign VGA_SL = 0;

`include "build_id.v"
localparam CONF_STR = {
	"MERA400;;",
	"-;",
	"O[11],Machine,MERA-400,MX-16;",
	"S4,IMG,Winchester (MX-16);",
	"F2,ROM,MEGA PROM (MX-16);",
	"-;",
	"S0,IMG,Floppy 0;",
	"S1,IMG,Floppy 1;",
	"S2,IMG,Floppy 2;",
	"S3,IMG,Floppy 3;",
	"T[9],Boot from floppy 0;",
	"-;",
	"F1,BIN,Load program;",
	"O[7],Start loaded program,Yes,No;",
	"O[8],Terminal device,15:4,15:0;",
	"O[14:13],Local echo,Auto,On,Off;",
	"O[10],Timer after reset,Off,On;",
	"O[15],Real-time clock,On,Off;",
	"-;",
	"O[2:1],Terminal speed,9600 baud,2400 baud,300 baud,Fastest;",
	"O[4:3],Screen colour,Green,Amber,White;",
	"O[5],Speed,Fastest,Original;",
	"O[122:121],Aspect ratio,Original,Full screen,[ARC1],[ARC2];",
	"-;",
	"R[0],Reset (CLEAR);",
	"V,v",`BUILD_DATE
};

wire         clk_sys, pll_locked, forced_scandoubler, ioctl_download, ioctl_wr;
wire   [1:0] buttons;
wire [127:0] status;
wire  [10:0] ps2_key;
wire  [24:0] ps2_mouse;
wire  [15:0] ps2_mouse_ext;
wire  [21:0] gamma_bus;
wire  [15:0] ioctl_index;
wire  [26:0] ioctl_addr;
wire   [7:0] ioctl_dout;

wire   [4:0] img_mounted, sd_rd, sd_wr, sd_ack;
wire         img_readonly, sd_buff_wr, fd_busy;
wire  [63:0] img_size;
wire  [31:0] sd_lba, hd_lba;
wire  [13:0] sd_buff_addr;
wire   [7:0] sd_buff_dout, sd_buff_din, hd_buff_din;
wire         hd_busy;

hps_io #(.CONF_STR(CONF_STR), .VDNUM(5)) hps_io
(
	.clk_sys(clk_sys), .HPS_BUS(HPS_BUS), .EXT_BUS(), .gamma_bus(gamma_bus),
	.forced_scandoubler(forced_scandoubler), .buttons(buttons), .status(status), .status_menumask(16'd0), .RTC(rtc),
	.ioctl_download(ioctl_download), .ioctl_wr(ioctl_wr), .ioctl_index(ioctl_index), .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout), .ioctl_wait(1'b0),
	.img_mounted(img_mounted), .img_readonly(img_readonly), .img_size(img_size),
	.sd_lba('{sd_lba, sd_lba, sd_lba, sd_lba, hd_lba}), .sd_blk_cnt('{6'd0, 6'd0, 6'd0, 6'd0, 6'd0}), .sd_rd(sd_rd), .sd_wr(sd_wr), .sd_ack(sd_ack),
	.sd_buff_addr(sd_buff_addr), .sd_buff_dout(sd_buff_dout), .sd_buff_din('{sd_buff_din, sd_buff_din, sd_buff_din, sd_buff_din, hd_buff_din}), .sd_buff_wr(sd_buff_wr),
	.ps2_key(ps2_key), .ps2_mouse(ps2_mouse), .ps2_mouse_ext(ps2_mouse_ext)
);

// ---- 8" floppies: disk images on the SD card -------------------------------------------
wire        s_rd, s_wr, s_prep, s_done, b_we;
wire  [1:0] s_drive, s_err;
wire [10:0] s_lsn;
wire  [6:0] b_addr;
wire  [7:0] b_wdata, b_rdata;

floppy_sd floppy_sd
(
	.clk(clk_sys),
	.s_rd(s_rd), .s_wr(s_wr), .s_prep(s_prep), .s_drive(s_drive), .s_lsn(s_lsn), .s_done(s_done), .s_err(s_err),
	.b_addr(b_addr), .b_we(b_we), .b_wdata(b_wdata), .b_rdata(b_rdata),
	.img_mounted(img_mounted[3:0]), .img_readonly(img_readonly), .img_size(img_size),
	.sd_lba(sd_lba), .sd_rd(sd_rd[3:0]), .sd_wr(sd_wr[3:0]), .sd_ack(sd_ack[3:0]),
	.sd_buff_addr(sd_buff_addr[8:0]), .sd_buff_dout(sd_buff_dout), .sd_buff_din(sd_buff_din), .sd_buff_wr(sd_buff_wr),
	.busy(fd_busy)
);

pll pll(.refclk(CLK_50M), .rst(1'b0), .outclk_0(clk_sys), .locked(pll_locked));  // 50 MHz

// machine: MERA-400 (2 Elwro memory modules) or MX-16 (CPU changes, 1 Elwro and 3 MEGA memory
// modules, MULTIX with a Winchester disk); changing it restarts the machine
wire mx16 = status[11];
wire prom_loading = ioctl_download && (ioctl_index[5:0] == 0 || ioctl_index[5:0] == 2);
reg  old_mx16;
reg  [15:0] mx_rst = 0;
always @(posedge clk_sys) begin
	old_mx16 <= mx16;
	// the MX-16 starts again when its PROM has been loaded or a disk image has been chosen
	if (old_mx16 != mx16 || (mx16 && (prom_loading || img_mounted[4]))) mx_rst <= 16'hffff;
	else if (mx_rst != 0) mx_rst <= mx_rst - 1'd1;
end

reg reset = 1;
always @(posedge clk_sys) reset <= RESET | status[0] | buttons[1] | ~pll_locked | (mx_rst != 0);

// Winchester image: 615 cylinders x 4 heads x 16 sectors x 512 bytes
reg hd_ready = 0;
always @(posedge clk_sys) if (img_mounted[4]) hd_ready <= img_size >= 64'd20152320;

// MEGA PROM (boot.rom, or chosen in the menu): 4096 words, the high byte first;
// after it, from byte 8192, the 256 bytes of the PROM of the real-time clock. Without them there is no clock
// (CROOK-5 loads its clock driver from that PROM and does not start when it is empty).
reg [15:0] prom_din; reg [11:0] prom_addr; reg prom_we;
reg  [7:0] cprom_din, cprom_addr; reg cprom_we, cprom_ok;
wire [64:0] rtc;

// ---- program file -> memory, from address 0; a word is two bytes, the high one first ------
wire loading = ioctl_download && ioctl_index[5:0] == 1;
reg [7:0] hi_byte;
reg [15:0] ext_din; reg [20:0] ext_addr; reg ext_we;
always @(posedge clk_sys) begin
	ext_we <= 0;
	if (loading & ioctl_wr) begin
		if (!ioctl_addr[0]) hi_byte <= ioctl_dout;
		else begin ext_din <= {hi_byte, ioctl_dout}; ext_addr <= {4'd0, ioctl_addr[17:1]}; ext_we <= !ioctl_addr[26:17]; end
	end
	prom_we <= 0;
	if (prom_loading & ioctl_wr) begin
		if (!ioctl_addr[0]) hi_byte <= ioctl_dout;
		else begin prom_din <= {hi_byte, ioctl_dout}; prom_addr <= ioctl_addr[12:1]; prom_we <= !ioctl_addr[26:13]; end
	end
	cprom_we <= 0;
	if (prom_loading & ioctl_wr) begin
		if (ioctl_addr == 0) cprom_ok <= 0;
		if (ioctl_addr[26:8] == 19'h20) begin cprom_din <= ioctl_dout; cprom_addr <= ioctl_addr[7:0]; cprom_we <= 1; cprom_ok <= 1; end
	end
end

// ---- control panel keys: from the keyboard, or pressed for the user -------------------
wire  [3:0] kb_fn, kb_rotary, fn, rotary;
wire        kb_fn_v, kb_fn_trig, kb_keys_trig, kb_rotary_trig, kb_stb, focus;
wire        fn_v, fn_trig, keys_trig, rotary_trig, work, stopped;
wire [15:0] kb_keys, keys;
wire  [7:0] kb_char;
wire [0:15] keys_pos;

reg old_loading, old_boot;
always @(posedge clk_sys) begin old_loading <= loading; old_boot <= status[9]; end

wire [2:0] term_dev = status[8] ? 3'd0 : 3'd4;
// CROOK-5 (crook5-p8f) reads devices 15:2 and 15:3 as terminals, so in the MX-16 the floppies move to 15:6
wire [2:0] flop_dev = mx16 ? 3'd6 : 3'd2;

panel_seq panel_seq
(
	.clk(clk_sys), .reset(reset),
	.load_begin(~old_loading & loading), .load_end(old_loading & ~loading), .autostart(~status[7]), .clock_on(status[10]), .mx16(mx16),
	.boot(~old_boot & status[9]), .boot_ic({6'b101000, 2'b00, flop_dev, 4'd15, 1'b0}), .stopped(stopped),
	.kb_fn(kb_fn), .kb_fn_v(kb_fn_v), .kb_fn_trig(kb_fn_trig), .kb_keys(kb_keys), .kb_keys_trig(kb_keys_trig),
	.kb_rotary(kb_rotary), .kb_rotary_trig(kb_rotary_trig),
	.fn(fn), .fn_v(fn_v), .fn_trig(fn_trig), .keys(keys), .keys_trig(keys_trig),
	.rotary(rotary), .rotary_trig(rotary_trig), .work(work)
);

wire [0:15] leds;
wire [0:9]  indicators;
wire [0:3]  rotary_pos;
wire  [7:0] tx_data;
wire        tx_stb, tx_done, t_stb, t_done;
wire  [7:0] t_data;
echo echo
(
	.clk(clk_sys), .reset(reset), .en(status[14:13] == 2'd1 || (status[14:13] == 2'd0 && mx16)),      // Auto: on in the MX-16, whose CROOK-5 does not echo
	.m_data(tx_data), .m_stb(tx_stb), .m_done(tx_done), .k_data(kb_char), .k_stb(kb_stb),
	.t_data(t_data), .t_stb(t_stb), .t_done(t_done)
);

reg old_mouse;
always @(posedge clk_sys) old_mouse <= ps2_mouse[24];
wire signed [7:0] scroll;
wire scroll_stb, scroll_home, help;
	wire [15:0] mon_addr, mon_data;
	wire [3:0] mon_idx;
keyboard keyboard
(
	.clk(clk_sys), .reset(reset), .ps2_key(ps2_key),
	.mon_addr(mon_addr), .help(help), .wheel_stb(old_mouse != ps2_mouse[24]), .wheel(ps2_mouse_ext[7:0]), .scroll(scroll), .scroll_stb(scroll_stb), .scroll_home(scroll_home),
	.ch_out(kb_char), .char_stb(kb_stb), .focus(focus),
	.fn(kb_fn), .fn_v(kb_fn_v), .fn_trig(kb_fn_trig), .keys(kb_keys), .keys_trig(kb_keys_trig),
	.rotary(kb_rotary), .rotary_trig(kb_rotary_trig), .keys_cur(keys_pos), .rotary_cur(rotary_pos),
	.work(work), .mode(indicators[0]), .clock_on(indicators[2])
);

mera400 #(.CLK_HZ(50_000_000)) mera400
(
	.clk(clk_sys),
	.fn(fn), .fn_v(fn_v), .fn_trig(fn_trig), .keys(keys), .keys_trig(keys_trig),
	.rotary(rotary), .rotary_trig(rotary_trig),
	.leds(leds), .indicators(indicators), .rotary_pos(rotary_pos), .keys_pos(keys_pos), .stopped(stopped),
	.mem_delay(status[5] ? 8'd105 : 8'd0), .term_dev(term_dev), .flop_dev(flop_dev),
	.clock_en(~status[15] & cprom_ok), .rtc(rtc), .cprom_addr(cprom_addr), .cprom_din(cprom_din), .cprom_we(cprom_we),
	.elwro_cnt(mx16 ? 3'd1 : 3'd2), .mega_en(mx16), .cpu_mod(mx16), .multix_en(mx16), .multix_fast(1'b0),
	.prom_addr(prom_addr), .prom_din(prom_din), .prom_we(prom_we),
	.hd_ready(hd_ready), .hd_line(5'd28), .hd_lba(hd_lba), .hd_rd(sd_rd[4]), .hd_wr(sd_wr[4]), .hd_ack(sd_ack[4]),
	.hd_buff_addr(sd_buff_addr[8:0]), .hd_buff_dout(sd_buff_dout), .hd_buff_din(hd_buff_din), .hd_buff_wr(sd_buff_wr),
	.hd_busy(hd_busy),
	.s_rd(s_rd), .s_wr(s_wr), .s_prep(s_prep), .s_drive(s_drive), .s_lsn(s_lsn), .s_done(s_done), .s_err(s_err),
	.b_addr(b_addr), .b_we(b_we), .b_wdata(b_wdata), .b_rdata(b_rdata), .motor(),
	.term_tx_data(tx_data), .term_tx_stb(tx_stb), .term_tx_done(tx_done),
	.term_rx_data(kb_char), .term_rx_stb(kb_stb),
	.ext_addr(ioctl_download ? ext_addr : {5'd0, mon_addr + mon_idx}), .ext_din(ext_din), .ext_we(ext_we), .ext_dout(mon_data)
);

wire [7:0] r, g, b;
wire hblank, vblank, hsync, vsync, ce_pix, bell;
terminal #(.CLK_HZ(50_000_000)) terminal
(
	.clk(clk_sys), .reset(reset),
	.tx_data(t_data), .tx_stb(t_stb), .tx_done(t_done), .speed(status[2:1]), .bell(bell),
	.leds(leds), .keys(keys_pos), .indicators(indicators), .rotary(rotary_pos), .focus(focus), .help(help), .mon_addr(mon_addr), .mon_idx(mon_idx), .mon_data(mon_data),
	.scroll(scroll), .scroll_stb(scroll_stb), .scroll_home(scroll_home),
	.colour(status[4:3]), .ce_pix(ce_pix), .r(r), .g(g), .b(b),
	.hsync(hsync), .vsync(vsync), .hblank(hblank), .vblank(vblank)
);

// terminal bell: 1 kHz for a tenth of a second
reg [22:0] bell_cnt; reg [14:0] tone; reg spk;
always @(posedge clk_sys) begin
	if (bell) bell_cnt <= 23'd5_000_000;
	else if (bell_cnt) bell_cnt <= bell_cnt - 1'd1;
	tone <= tone + 1'd1;
	if (tone == 24_999) begin tone <= 0; spk <= ~spk; end
end
assign AUDIO_S = 0;
assign AUDIO_MIX = 0;
assign AUDIO_L = (bell_cnt != 0 && spk) ? 16'h1800 : 16'h0000;
assign AUDIO_R = AUDIO_L;

wire [1:0] ar = status[122:121];
assign VIDEO_ARX = (!ar) ? 12'd4 : (ar - 1'd1);
assign VIDEO_ARY = (!ar) ? 12'd3 : 12'd0;
assign CLK_VIDEO = clk_sys;

video_mixer #(.LINE_LENGTH(640), .GAMMA(1)) video_mixer
(
	.CLK_VIDEO(CLK_VIDEO), .CE_PIXEL(CE_PIXEL), .ce_pix(ce_pix),
	.scandoubler(1'b0), .hq2x(1'b0), .gamma_bus(gamma_bus),
	.R(r), .G(g), .B(b),
	.HSync(hsync), .VSync(vsync), .HBlank(hblank), .VBlank(vblank),
	.HDMI_FREEZE(1'b0), .freeze_sync(),
	.VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B), .VGA_VS(VGA_VS), .VGA_HS(VGA_HS), .VGA_DE(VGA_DE)
);
endmodule
