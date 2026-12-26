// MERA-400 for MiSTer: the machine. CPU (mera400f by Jakub Filipowicz), control panel logic,
// power-on reset, interface arbitration, Elwro-like memory and a character channel.
// License: GPL-2.0 or later.
module mera400 #(
	parameter CLK_HZ  = 50_000_000,
	parameter MODULES = 2,             // memory modules of 32k words
	parameter [3:0] CCHAR_CHAN = 4'd15,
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
	input   [2:0] term_dev,    // device numbers in the character channel
	input   [2:0] flop_dev,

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
	input  [16:0] ext_addr,
	input  [15:0] ext_din,
	input         ext_we,
	output [15:0] ext_dout
);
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
	wire        b_w   = c_dw, b_r = c_dr, b_s = c_ds, b_f = c_df;
	wire        b_in  = c_din | io_din;
	wire        b_ok  = c_dok | m_ok | io_dok;
	wire        b_en  = io_den;
	wire [0:3]  b_nb  = c_dnb;
	wire [0:15] b_ad  = c_dad;
	wire [0:15] b_dt  = c_ddt | m_ddt | io_ddt | io_ddt_int;

	// interface reservation: the CPU first, then the channel
	always @(posedge clk) begin
		if (c_zg & ~io_zw) c_zw <= 1;
		else begin
			c_zw <= 0;
			if (io_zg & ~c_zw) io_zw <= 1; else io_zw <= 0;
		end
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
		.zegar(zegar),
		.p0(p0), .w(leds), .hlt_n(hlt_n), .p(p), .run(run), ._wait(_wait), .irq(irq), .q(q), .mc_0(mc_0), .awaria(awaria),
		.dmcl(c_dmcl), .dw(c_dw), .dr(c_dr), .ds(c_ds), .df(c_df), .din(c_din), .dok(c_dok),
		.dqb(c_dqb), .dpn(c_dpn), .dnb(c_dnb), .dad(c_dad), .ddt(c_ddt),
		.rpa(1'b0), .rin(io_din), .rok(m_ok | io_dok), .ren(b_en), .rpe(1'b0), .rpn(1'b0), .rdt(m_ddt | io_ddt | io_ddt_int),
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
	mem #(.MODULES(MODULES)) MEM
	(
		.clk(clk), .reset(dcl | c_dmcl), .reset_hold(m_hold),
		.nb(b_nb), .ad(b_ad), .rdt(c_ddt), .ddt(m_ddt), .w(b_w), .r(b_r), .s(b_s), .ok(m_ok),
		.delay(mem_delay),
		.b_addr(ext_addr), .b_din(ext_din), .b_we(ext_we), .b_dout(ext_dout)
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

	genvar i;
	generate
		for (i = 0; i < 8; i = i + 1) begin : UNITS
			wire t = term_dev == i, f = flop_dev == i && !t;
			assign u_ok[i]    = t ? t_ok    : f ? f_ok    : 1'b0;
			assign u_en[i]    = t ? t_en    : f ? f_en    : 1'b0;
			assign u_irq[i]   = t ? t_irq   : f ? f_irq   : 1'b0;
			assign u_rdata[i] = t ? t_rdata : f ? f_rdata : 16'd0;
			assign u_spec[i]  = t ? t_spec  : f ? f_spec  : 8'd0;
		end
	endgenerate
endmodule
