// MERA-400 for MiSTer: MULTIX peripheral processor with a Winchester disk.
// The real MULTIX was a separate computer (Intel 8085 with its own program) on the interface of
// the MERA-400. Here it is a small RISC-V processor (PicoRV32 by Claire Wolf) running a program
// (firmware/multix.c) that behaves the way the MULTIX of the em400 emulator does. This module is
// the hardware around it: the interface slave (commands from the CPU), the interface master
// (memory access and interrupts) and the disk sector buffer. License: GPL-2.0 or later.
//
// I/O address N on the AD lines: N[0:2] command, N[3:10] logical line, N[11:14] channel, N[15]=0.
module multix #(
	parameter [3:0] CHAN = 4'd1,
	parameter CLK_HZ = 50_000_000
)(
	input         clk,
	input         reset,          // interface CL
	input         present,
	input         fast,           // short start-up and configuration delays (em400 "timing = none")

	// interface, slave side
	input         rs, rf,
	input  [0:15] rad,
	input  [0:15] rdt,            // data from the CPU
	output        dok, den,
	output [0:15] ddt,

	// interface, master side
	output reg    zg = 0,
	input         zw,
	output        din, dr, dw,
	output [0:3]  dnb,
	output [0:15] dad,
	output [0:15] ddt_m,
	input         rok,
	input  [0:15] mdt,            // data from the memory

	// disk image, 512-byte sectors (signals as on the MiSTer SD card interface)
	input         hd_ready,
	input   [4:0] hd_line,        // physical line the drive is on
	output reg [31:0] hd_lba,
	output reg    hd_rd = 0, hd_wr = 0,
	input         hd_ack,
	input   [8:0] hd_buff_addr,
	input   [7:0] hd_buff_dout,
	output  [7:0] hd_buff_din,
	input         hd_buff_wr,
	output        busy            // disk activity lamp
);
	// ---- registers shared by both sides -------------------------------------------------
	reg         inited = 0;         // start-up done: commands are accepted
	reg  [15:0] intspec;          // interrupt specification waiting for the CPU (0 = none)
	reg         push;             // the CPU took the specification: the next one may be reported
	reg         irq_req;          // report an interrupt to the CPU

	reg  [27:0] fifo [16];        // commands for the processor: {command, line, argument}
	reg   [4:0] f_wr, f_rd;
	wire        f_empty = f_wr == f_rd;
	wire        f_full  = f_wr[3:0] == f_rd[3:0] && f_wr[4] != f_rd[4];

	// ---- interface slave ----------------------------------------------------------------------
	wire       sel  = present & (rs | rf) & ~rad[15] & (rad[11:14] == CHAN);
	wire [3:0] cmd  = {rf, rad[0:2]};
	wire       chan_cmd = cmd == 4'd8;
	reg        s_resp, r_ok, r_en, soft_reset;
	reg [15:0] r_dt;
	assign dok = sel & s_resp & r_ok;
	assign den = sel & s_resp & r_en;
	assign ddt = (sel & rf & s_resp & r_ok) ? r_dt : 16'd0;

	wire rst = reset | soft_reset | ~present;
	reg [4:0] cpu_rst = 5'd31;
	wire resetn = cpu_rst == 0;

	// ---- processor ---------------------------------------------------------------------------------
	wire        mem_valid, mem_instr;
	reg         mem_ready;
	wire [31:0] mem_addr, mem_wdata;
	wire  [3:0] mem_wstrb;
	reg  [31:0] io_q;

	picorv32 #(
		.ENABLE_COUNTERS(0), .ENABLE_COUNTERS64(0), .ENABLE_REGS_DUALPORT(1), .BARREL_SHIFTER(1),
		.COMPRESSED_ISA(0), .CATCH_MISALIGN(0), .CATCH_ILLINSN(0), .ENABLE_MUL(0), .ENABLE_DIV(0),
		.ENABLE_IRQ(0), .PROGADDR_RESET(32'h0), .STACKADDR(32'h4000)
	) RV (
		.clk(clk), .resetn(resetn), .trap(),
		.mem_valid(mem_valid), .mem_instr(mem_instr), .mem_ready(mem_ready),
		.mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb), .mem_rdata(mem_rdata),
		.mem_la_read(), .mem_la_write(), .mem_la_addr(), .mem_la_wdata(), .mem_la_wstrb(),
		.pcpi_valid(), .pcpi_insn(), .pcpi_rs1(), .pcpi_rs2(), .pcpi_wr(1'b0), .pcpi_rd(32'd0), .pcpi_wait(1'b0), .pcpi_ready(1'b0),
		.irq(32'd0), .eoi(), .trace_valid(), .trace_data()
	);

	// program and data: 16 kB, one byte lane per array so that it becomes block RAM with byte writes
	reg [7:0] fw0 [4096], fw1 [4096], fw2 [4096], fw3 [4096];
	initial begin
		$readmemh("rtl/multix_fw0.hex", fw0); $readmemh("rtl/multix_fw1.hex", fw1);
		$readmemh("rtl/multix_fw2.hex", fw2); $readmemh("rtl/multix_fw3.hex", fw3);
	end
	wire        sel_ram = mem_valid & ~mem_addr[16];
	wire        sel_io  = mem_valid &  mem_addr[16] & ~mem_addr[12];
	wire        sel_buf = mem_valid &  mem_addr[16] &  mem_addr[12];
	wire [11:0] ra = mem_addr[13:2];
	reg  [31:0] ram_q;
	always @(posedge clk) begin
		if (sel_ram & mem_wstrb[0]) fw0[ra] <= mem_wdata[7:0];
		if (sel_ram & mem_wstrb[1]) fw1[ra] <= mem_wdata[15:8];
		if (sel_ram & mem_wstrb[2]) fw2[ra] <= mem_wdata[23:16];
		if (sel_ram & mem_wstrb[3]) fw3[ra] <= mem_wdata[31:24];
		ram_q <= {fw3[ra], fw2[ra], fw1[ra], fw0[ra]};
	end

	// disk sector buffer
	wire [7:0] buf_q;
	wire [31:0] mem_rdata = sel_ram ? ram_q : sel_buf ? {24'd0, buf_q} : io_q;
	dpram #(.AW(9), .DW(8)) HDBUF
	(
		.clk(clk),
		.a_addr(mem_addr[10:2]), .a_din(mem_wdata[7:0]), .a_we(sel_buf & mem_wstrb[0] & ~mem_ready), .a_dout(buf_q),
		.b_addr(hd_buff_addr), .b_din(hd_buff_dout), .b_we(hd_buff_wr & hd_ack), .b_dout(hd_buff_din)
	);

	// microsecond timer
	localparam DIV = CLK_HZ / 1_000_000;
	reg  [7:0] pre;
	reg [31:0] usec;
	always @(posedge clk) begin
		if (pre == DIV - 1) begin pre <= 0; usec <= usec + 1'd1; end else pre <= pre + 1'd1;
	end

	// ---- interface master: memory access and interrupt report --------------------------------------
	localparam M_IDLE = 3'd0, M_REQ = 3'd1, M_ACT = 3'd2, M_REL = 3'd3, M_DONE = 3'd4;
	localparam K_INT = 2'd0, K_RD = 2'd1, K_WR = 2'd2;
	reg  [2:0] m_st = M_IDLE;
	reg  [1:0] m_kind;
	reg [19:0] m_addr;            // {NB, address}
	reg [15:0] m_wdata, m_rdata;
	reg        m_err;
	reg [10:0] m_cnt;
	reg        m_go, m_wr;        // request from the processor
	wire       act = zg & zw & (m_st == M_ACT);
	assign din   = act & (m_kind == K_INT);
	assign dr    = act & (m_kind == K_RD);
	assign dw    = act & (m_kind == K_WR);
	assign dnb   = (act & m_kind != K_INT) ? m_addr[19:16] : 4'd0;
	assign dad   = (act & m_kind != K_INT) ? m_addr[15:0] : 16'd0;
	assign ddt_m = din ? {11'd0, CHAN, 1'b0} : dw ? m_wdata : 16'd0;

	// ---- disk ----------------------------------------------------------------------------------------------
	reg [1:0] hd_st = 0;           // 0 idle, 1 wait for ack, 2 wait for the end
	reg       hd_go, hd_go_wr;
	assign busy = hd_st != 0;

	localparam R_STATUS = 4'h0, R_CMD = 4'h1, R_CTRL = 4'h2, R_INTSPEC = 4'h3, R_MADDR = 4'h4, R_MDATA = 4'h5,
	           R_HDLBA = 4'h8, R_HDCMD = 4'h9, R_TIMER = 4'hA;
	wire [3:0] reg_n = mem_addr[5:2];
	wire       io_wr = |mem_wstrb;
	wire [31:0] status = {19'd0, hd_line, fast, intspec != 0, m_err, 1'b0, hd_st != 0, hd_ready, push, ~f_empty};

	always @(posedge clk) begin
		mem_ready <= 0;
		soft_reset <= 0;
		if (cpu_rst) cpu_rst <= cpu_rst - 1'd1;

		// --- processor bus
		if (sel_ram & ~mem_ready) mem_ready <= 1;
		if (sel_buf & ~mem_ready) mem_ready <= 1;
		if (sel_io & ~mem_ready & resetn) begin
			case (reg_n)
				R_STATUS:  begin io_q <= status; mem_ready <= 1; end
				R_CMD:     begin
					io_q <= f_empty ? 32'd0 : {4'h8, fifo[f_rd[3:0]]};
					if (!f_empty) f_rd <= f_rd + 1'd1;
					mem_ready <= 1;
				end
				R_CTRL:    begin
					if (io_wr & mem_wdata[0]) inited <= 1;
					if (io_wr & mem_wdata[1]) push <= 0;
					mem_ready <= 1;
				end
				R_INTSPEC: begin
					if (io_wr) begin
						if (intspec == 0) begin intspec <= mem_wdata[15:0]; irq_req <= 1; end
					end else begin
						io_q <= {16'd0, intspec}; intspec <= 0;
					end
					mem_ready <= 1;
				end
				R_MADDR:   begin
					if (io_wr) begin m_addr <= mem_wdata[19:0]; m_err <= 0; end
					mem_ready <= 1;
				end
				R_MDATA:   begin    // one word from or to the memory of the MERA-400; the address moves on
					if (m_st == M_DONE && m_go) begin
						m_go <= 0; io_q <= {16'd0, m_rdata}; mem_ready <= 1;
						m_addr[15:0] <= m_addr[15:0] + 1'd1;
					end else if (!m_go) begin
						if (m_err) mem_ready <= 1;             // after a failed access the rest of the block is skipped
						else begin m_go <= 1; m_wr <= io_wr; m_wdata <= mem_wdata[15:0]; end
					end
				end
				R_HDLBA:   begin if (io_wr) hd_lba <= mem_wdata; mem_ready <= 1; end
				R_HDCMD:   begin    // 1 = read the sector into the buffer, 2 = write the buffer
					if (hd_go && hd_st == 0 && !hd_rd && !hd_wr) begin hd_go <= 0; mem_ready <= 1; end
					else if (!hd_go && hd_st == 0) begin
						if (hd_ready && io_wr) begin hd_go <= 1; hd_st <= 1; hd_rd <= mem_wdata[0]; hd_wr <= mem_wdata[1]; end
						else mem_ready <= 1;
					end
				end
				R_TIMER:   begin io_q <= usec; mem_ready <= 1; end
				default:   mem_ready <= 1;
			endcase
		end

		// --- disk
		case (hd_st)
			2'd1: if (hd_ack) begin hd_rd <= 0; hd_wr <= 0; hd_st <= 2'd2; end
			2'd2: if (!hd_ack) hd_st <= 2'd0;
			default: ;
		endcase

		// --- interface master
		case (m_st)
			M_IDLE: begin
				m_cnt <= 0;
				if (irq_req) begin m_kind <= K_INT; zg <= 1; m_st <= M_REQ; end
				else if (m_go) begin m_kind <= m_wr ? K_WR : K_RD; zg <= 1; m_st <= M_REQ; end
			end
			M_REQ:  if (zw) m_st <= M_ACT;
			M_ACT:  begin
				m_cnt <= m_cnt + 1'd1;
				if (rok) begin
					m_rdata <= mdt;
					if (m_kind == K_INT) irq_req <= 0;
					zg <= 0; m_st <= M_REL;
				end else if (&m_cnt) begin               // nobody answered
					if (m_kind != K_INT) m_err <= 1;
					m_rdata <= 0; zg <= 0; m_st <= M_REL;
				end
			end
			M_REL:  if (!rok) m_st <= (m_kind == K_INT) ? M_IDLE : M_DONE;
			M_DONE: if (!m_go) m_st <= M_IDLE;
			default: m_st <= M_IDLE;
		endcase

		// --- interface slave
		if (!s_resp) begin
			if (sel) begin
				r_ok <= 0; r_en <= 0; r_dt <= 0;
				if (chan_cmd && rad[3:4] == 2'b01) begin        // interrupt specification
					r_ok <= 1; r_dt <= intspec; intspec <= 0; push <= 1;
				end
				else if (chan_cmd && rad[3:4] == 2'b10) r_ok <= 1;   // does the channel exist?
				else if (chan_cmd && rad[3:4] == 2'b00) begin        // reset
					r_ok <= 1; soft_reset <= 1;
				end
				else if (!inited || f_full) r_en <= 1;
				else begin
					r_ok <= 1;
					fifo[f_wr[3:0]] <= {cmd, rad[3:10], rdt};
					f_wr <= f_wr + 1'd1;
				end
				s_resp <= 1;
			end
		end
		else if (!sel) s_resp <= 0;

		if (rst) begin
			inited <= 0; intspec <= 0; push <= 0; irq_req <= 0;
			f_wr <= 0; f_rd <= 0;
			zg <= 0; m_st <= M_IDLE; m_go <= 0; m_err <= 0;
			hd_go <= 0;
			cpu_rst <= 5'd31;
		end
		if (reset) s_resp <= 0;
	end
endmodule
