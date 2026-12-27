// MERA-400 for MiSTer: the machine. CPU (mera400f by Jakub Filipowicz), control panel logic,
// power-on reset, interface arbitration, Elwro-like memory and a character channel.
// License: GPL-2.0 or later.
module mera400 #(
	parameter CLK_HZ  = 50_000_000,
	parameter ELWRO_MODULES = 2,       // Elwro memory modules built in (32k words each)
	parameter MEGA_MODULES  = 2,       // MEGA memory modules built in (64k words each)
	parameter [3:0] CCHAR_CHAN = 4'd15,
	parameter [3:0] MULTIX_CHAN = 4'd1,
	parameter [7:0] TIMER_MS   = 8'd10
)(
	input         clk,

	// control panel: switches
	input   [3:0] fn,          // function key number (see pk.v)
	input         fn_v,        // its new position
	input         fn_trig,
	input  [0:15] keys,        // data keys
	input         keys_trig,
	input   [3:0] rotary,      // register selector
	input         rotary_trig,
	// control panel: lamps
	output [0:15] leds,        // data lamps (bus W)
	output [0:9]  indicators,  // MODE, STOP*N, CLOCK, Q, P, MC, IRQ, RUN, WAIT, ALARM
	output [0:3]  rotary_pos,
	output [0:15] keys_pos,    // data keys as the machine holds them
	output        stopped,     // the CPU is in the STOP state

	input   [7:0] mem_delay,
	input   [2:0] elwro_cnt,   // Elwro memory modules switched on
	input         mega_en,     // MEGA memory switched on
	input         cpu_mod,     // MX-16 changes of the CPU present
	input  [11:0] prom_addr,   // MEGA PROM contents
	input  [15:0] prom_din,
	input         prom_we,
	input         multix_en,   // MULTIX peripheral processor present
	input         multix_fast, // short MULTIX delays (for tests)

	// Winchester disk image of MULTIX, 512-byte sectors (as the MiSTer SD card interface)
	input         hd_ready,
	input   [4:0] hd_line,     // MULTIX physical line of the drive
	output [31:0] hd_lba,
	output        hd_rd, hd_wr,
	input         hd_ack,
	input   [8:0] hd_buff_addr,
	input   [7:0] hd_buff_dout,
	output  [7:0] hd_buff_din,
	input         hd_buff_wr,
	output        hd_busy,
	input   [2:0] term_dev,    // device numbers in the character channel
	input   [2:0] flop_dev,
	input         clock_en,    // MECLO real-time clock present (device 0 of the character channel)
	input  [64:0] rtc,         // the time of the MiSTer
	input   [7:0] cprom_addr,  // clock PROM contents
	input   [7:0] cprom_din,
	input         cprom_we,

	// operator terminal
	output  [7:0] term_tx_data,
	output        term_tx_stb,
	input         term_tx_done,
	input   [7:0] term_rx_data,
	input         term_rx_stb,

	// floppy disk storage (see uzfx.sv)
	output        s_rd, s_wr, s_prep,
	output  [1:0] s_drive,
	output [10:0] s_lsn,
	input         s_done,
	input   [1:0] s_err,
	output  [6:0] b_addr,
	output        b_we,
	output  [7:0] b_wdata,
	input   [7:0] b_rdata,
	output        motor,

	// memory access from outside (program loading)
	input  [20:0] ext_addr,
	input  [15:0] ext_din,
	input         ext_we,
	output [15:0] ext_dout
);
	// machine configuration, registered
	reg       r_cpu_mod, r_mega_en, r_multix_en, r_multix_fast, r_hd_ready, r_clock_en;
	reg [2:0] r_elwro_cnt;
	reg [4:0] r_hd_line;
	always @(posedge clk) begin
		r_cpu_mod <= cpu_mod; r_mega_en <= mega_en; r_multix_en <= multix_en; r_multix_fast <= multix_fast;
		r_hd_ready <= hd_ready; r_clock_en <= clock_en; r_elwro_cnt <= elwro_cnt; r_hd_line <= hd_line;
	end

	// ---- interface (active high, wired OR of all drivers) ---------------------
	wire        c_dw, c_dr, c_ds, c_df, c_din, c_dok, c_dqb, c_dpn, c_dmcl;
	wire [0:3]  c_dnb;
	wire [0:15] c_dad, c_ddt;
	wire        c_zg;
	reg         c_zw;

	wire        m_ok, m_hold;
	wire [0:15] m_ddt;

	wire        io_dok, io_den, io_din, io_zg;
	wire [0:15] io_ddt, io_ddt_int;
	reg         io_zw;

	wire        dcl;                       // CLEAR key
	wire        off, pon, pout, clo, clm;

	wire        b_cl  = dcl | c_dmcl | m_hold;
	// MULTIX: slave answers, and its own cycles as a master (memory access, interrupt report)
	wire        x_dok, x_den, x_din, x_dr, x_dw, x_zg;
	wire [0:3]  x_dnb;
	wire [0:15] x_ddt, x_dad, x_ddt_m;
	reg         x_zw;

	wire        b_w   = c_dw | x_dw, b_r = c_dr | x_dr, b_s = c_ds, b_f = c_df;
	wire        b_in  = c_din | io_din | x_din;
	wire        b_ok  = c_dok | m_ok | io_dok | x_dok;
	wire        b_en  = io_den | x_den;
	wire [0:3]  b_nb  = c_dnb | x_dnb;
	wire [0:15] b_ad  = c_dad | x_dad;
	wire [0:15] b_dt  = c_ddt | m_ddt | io_ddt | io_ddt_int | x_ddt | x_ddt_m;

	// interface reservation: the CPU first, then the character channel, then MULTIX
	always @(posedge clk) begin
		if (c_zw)       begin if (~c_zg)  c_zw  <= 0; end
		else if (io_zw) begin if (~io_zg) io_zw <= 0; end
		else if (x_zw)  begin if (~x_zg)  x_zw  <= 0; end
		else if (c_zg)  c_zw  <= 1;
		else if (io_zg) io_zw <= 1;
		else if (x_zg)  x_zw  <= 1;
	end

	// ---- CPU -------------------------------------------------------------------
	wire [0:15] kl;
	wire zegar, wre, rsa, rsb, rsc, wic, wac, war, wir, wrs, wrz, wkb;
	wire panel_store, panel_fetch, panel_load, panel_bin;
	wire oprq, stop, start, work, mode, step, stop_n, cycle;
	wire p0, hlt_n, p, run, _wait, irq, q, mc_0, awaria;

	cpu #(
		.CPU_NUMBER(1'b0), .AWP_PRESENT(1'b1), .INOU_USER_ILLEGAL(1'b0), .STOP_ON_NOMEM(1'b1),
		.LOW_MEM_WRITE_DENY(1'b0), .ALARM_DLY_TICKS(9'd500), .ALARM_TICKS(2'd3)
	) CPU0 (
		.clk_sys(clk),
		.off(off), .pon(pon), .pout(pout), .clm(clm), .clo(clo),
		.kl(kl), .panel_store(panel_store), .panel_fetch(panel_fetch), .panel_load(panel_load), .panel_bin(panel_bin),
		.oprq(oprq), .stop(stop), .start(start), .work(work), .mode(mode), .step(step), .stop_n(stop_n), .cycle(cycle),
		.wre(wre), .rsa(rsa), .rsb(rsb), .rsc(rsc),
		.wic(wic), .wac(wac), .war(war), .wir(wir), .wrs(wrs), .wrz(wrz), .wkb(wkb),
		.zegar(zegar), .mod_present(r_cpu_mod),
		.p0(p0), .w(leds), .hlt_n(hlt_n), .p(p), .run(run), ._wait(_wait), .irq(irq), .q(q), .mc_0(mc_0), .awaria(awaria),
		.dmcl(c_dmcl), .dw(c_dw), .dr(c_dr), .ds(c_ds), .df(c_df), .din(c_din), .dok(c_dok),
		.dqb(c_dqb), .dpn(c_dpn), .dnb(c_dnb), .dad(c_dad), .ddt(c_ddt),
		.rpa(1'b0), .rin(io_din | x_din), .rok(m_ok | io_dok | x_dok), .ren(b_en), .rpe(1'b0), .rpn(1'b0), .rdt(m_ddt | io_ddt | io_ddt_int | x_ddt | x_ddt_m),
		.zg(c_zg), .zw(c_zw), .zz()
	);

	assign keys_pos = kl;
	assign stopped  = p0;

	// ---- control panel logic ------------------------------------------------------
	pk #(.TIMER_CYCLE_MS(TIMER_MS), .CLK_SYS_HZ(CLK_HZ)) PK
	(
		.clk_sys(clk), .hlt_n(hlt_n), .off(off),
		.work(work), .stop(stop), .start(start), .mode(mode), .stop_n(stop_n), .p0(p0), .kl(kl), .dcl(dcl),
		.step(step), .fetch(panel_fetch), .store(panel_store), .cycle(cycle), .load(panel_load), .bin(panel_bin), .oprq(oprq),
		.zegar(zegar), .p(p), .mc_0(mc_0), .alarm(awaria), ._wait(_wait), .irq(irq), .q(q), .run(run),
		.wre(wre), .rsa(rsa), .rsb(rsb), .rsc(rsc), .wic(wic), .wac(wac), .war(war), .wir(wir), .wrs(wrs), .wrz(wrz), .wkb(wkb),
		.indicators(indicators), .rotary_pos(rotary_pos),
		.rotary_in(rotary), .rotary_trig(rotary_trig), .keys(keys), .keys_trig(keys_trig),
		.fn(fn), .fn_v(fn_v), .fn_trig(fn_trig)
	);

	puks PUKS(.clk_sys(clk), .rcl(b_cl), .dcl(dcl), .off(off), .pout(pout), .pon(pon), .clo(clo), .clm(clm));

	// ---- memory ----------------------------------------------------------------------
	mem #(.ELWRO_MODULES(ELWRO_MODULES), .MEGA_MODULES(MEGA_MODULES)) MEM
	(
		.clk(clk), .reset(dcl | c_dmcl), .clear_key(dcl), .reset_hold(m_hold),
		.elwro_cnt(r_elwro_cnt), .mega_en(r_mega_en), .prom_addr(prom_addr), .prom_din(prom_din), .prom_we(prom_we),
		.nb(b_nb), .ad(b_ad), .rdt(c_ddt | x_ddt_m), .ddt(m_ddt), .w(b_w), .r(b_r), .s(b_s), .ok(m_ok),
		.delay(mem_delay),
		.b_addr(ext_addr), .b_din(ext_din), .b_we(ext_we), .b_dout(ext_dout)
	);

	// ---- MULTIX ------------------------------------------------------------------------------
	multix #(.CHAN(MULTIX_CHAN), .CLK_HZ(CLK_HZ)) MULTIX
	(
		.clk(clk), .reset(b_cl), .present(r_multix_en), .fast(r_multix_fast),
		.rs(c_ds), .rf(c_df), .rad(c_dad), .rdt(c_ddt), .dok(x_dok), .den(x_den), .ddt(x_ddt),
		.zg(x_zg), .zw(x_zw), .din(x_din), .dr(x_dr), .dw(x_dw), .dnb(x_dnb), .dad(x_dad), .ddt_m(x_ddt_m),
		.rok(c_dok | m_ok), .mdt(m_ddt),
		.hd_ready(r_hd_ready), .hd_line(r_hd_line), .hd_lba(hd_lba), .hd_rd(hd_rd), .hd_wr(hd_wr), .hd_ack(hd_ack),
		.hd_buff_addr(hd_buff_addr), .hd_buff_dout(hd_buff_dout), .hd_buff_din(hd_buff_din), .hd_buff_wr(hd_buff_wr),
		.busy(hd_busy)
	);

	// ---- character channel -------------------------------------------------------------
	wire        u_stb, u_in;
	wire  [2:0] u_num;
	wire  [5:0] u_cmd;
	wire [15:0] u_wdata;
	wire  [7:0] u_ok, u_en, u_irq, u_ack;
	wire [15:0] u_rdata [8];
	wire  [7:0] u_spec  [8];

	cchar #(.CHAN(CCHAR_CHAN)) CCHAR
	(
		.clk(clk), .reset(b_cl),
		.rs(b_s), .rf(b_f), .rad(b_ad), .rdt(c_ddt), .dok(io_dok), .den(io_den), .ddt(io_ddt),
		.zg(io_zg), .zw(io_zw), .din(io_din), .ddt_int(io_ddt_int), .rok(c_dok),
		.u_stb(u_stb), .u_in(u_in), .u_num(u_num), .u_cmd(u_cmd), .u_wdata(u_wdata),
		.u_ok(u_ok), .u_en(u_en), .u_rdata(u_rdata), .u_irq(u_irq), .u_spec(u_spec), .u_ack(u_ack)
	);

	wire        t_ok, t_en, t_irq, f_ok, f_en, f_irq;
	wire [15:0] t_rdata, f_rdata;
	wire  [7:0] t_spec, f_spec;

	uzdat #(.CLK_HZ(CLK_HZ)) UZDAT
	(
		.clk(clk), .reset(b_cl),
		.stb(u_stb && u_num == term_dev), .cin(u_in), .cmd(u_cmd), .wdata(u_wdata),
		.ok(t_ok), .en(t_en), .rdata(t_rdata), .irq(t_irq), .spec(t_spec), .ack(u_ack[term_dev]),
		.tx_data(term_tx_data), .tx_stb(term_tx_stb), .tx_done(term_tx_done),
		.rx_data(term_rx_data), .rx_stb(term_rx_stb)
	);

	uzfx UZFX
	(
		.clk(clk), .reset(b_cl),
		.stb(u_stb && u_num == flop_dev), .cin(u_in), .cmd(u_cmd), .wdata(u_wdata),
		.ok(f_ok), .en(f_en), .rdata(f_rdata), .irq(f_irq), .spec(f_spec), .ack(u_ack[flop_dev]),
		.s_rd(s_rd), .s_wr(s_wr), .s_prep(s_prep), .s_drive(s_drive), .s_lsn(s_lsn), .s_done(s_done), .s_err(s_err),
		.b_addr(b_addr), .b_we(b_we), .b_wdata(b_wdata), .b_rdata(b_rdata), .motor(motor)
	);

	// real-time clock: device 0, when the terminal or the floppies are not there
	localparam [2:0] CLOCK_DEV = 3'd0;
	wire        k_ok, k_en, k_irq;
	wire [15:0] k_rdata;
	wire  [7:0] k_spec;
	wire        k_present = r_clock_en && term_dev != CLOCK_DEV && flop_dev != CLOCK_DEV;

	meclo #(.CLK_HZ(CLK_HZ / 10 * TIMER_MS)) MECLO      // the tests shorten the second together with the timer
	(
		.clk(clk), .reset(b_cl), .present(k_present),
		.stb(u_stb && u_num == CLOCK_DEV), .cin(u_in), .cmd(u_cmd),
		.ok(k_ok), .en(k_en), .rdata(k_rdata), .irq(k_irq), .spec(k_spec), .ack(u_ack[CLOCK_DEV] & k_present),
		.rtc(rtc), .prom_addr(cprom_addr), .prom_din(cprom_din), .prom_we(cprom_we)
	);

	genvar i;
	generate
		for (i = 0; i < 8; i = i + 1) begin : UNITS
			wire t = term_dev == i, f = flop_dev == i && !t, k = CLOCK_DEV == i && k_present;
			assign u_ok[i]    = t ? t_ok    : f ? f_ok    : k ? k_ok    : 1'b0;
			assign u_en[i]    = t ? t_en    : f ? f_en    : k ? k_en    : 1'b0;
			assign u_irq[i]   = t ? t_irq   : f ? f_irq   : k ? k_irq   : 1'b0;
			assign u_rdata[i] = t ? t_rdata : f ? f_rdata : k ? k_rdata : 16'd0;
			assign u_spec[i]  = t ? t_spec  : f ? f_spec  : k ? k_spec  : 8'd0;
		end
	endgenerate
endmodule
