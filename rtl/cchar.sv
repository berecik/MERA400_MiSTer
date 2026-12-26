// MERA-400 for MiSTer: character channel ("kanal znakowy") with up to 8 device controllers.
// Behaviour follows the em400 emulator (io/cchar/cchar.c). License: GPL-2.0 or later.
//
// I/O address N on the interface AD lines: N[0:5] command, N[8:10] device, N[11:14] channel, N[15]=0.
module cchar #(parameter [3:0] CHAN = 4'd15)
(
	input         clk,
	input         reset,          // interface CL

	// interface, slave side
	input         rs, rf,         // send (OU) / fetch (IN)
	input  [0:15] rad,
	input  [0:15] rdt,
	output        dok, den,
	output [0:15] ddt,

	// interface, master side: interrupt report
	output reg    zg,
	input         zw,
	output        din,
	output [0:15] ddt_int,
	input         rok,

	// device controllers
	output reg       u_stb,       // one clock: command for unit u_num
	output reg       u_in,        // 1 = IN (fetch), 0 = OU (send)
	output reg [2:0] u_num,
	output reg [5:0] u_cmd,
	output reg [15:0] u_wdata,
	input      [7:0] u_ok,        // answers, valid one clock after u_stb
	input      [7:0] u_en,
	input     [15:0] u_rdata [8],
	input      [7:0] u_irq,       // unit has an interrupt to report
	input      [7:0] u_spec [8],  // its specification
	output reg [7:0] u_ack        // one clock: specification taken
);
	wire sel = (rs | rf) & ~rad[15] & (rad[11:14] == CHAN);
	wire [5:0] cmd = rad[0:5];
	wire chan_cmd = cmd[5:3] == 3'b000;

	localparam IDLE = 3'd0, UNIT = 3'd1, UNIT2 = 3'd2, RESP = 3'd3, HOLD = 3'd4;
	reg [2:0] st = IDLE;
	reg r_ok, r_en;
	reg [15:0] r_dt;

	reg       rep;            // an interrupt was reported to the CPU and not served yet
	reg [2:0] rep_dev;
	reg       send;           // interrupt transaction in progress

	// lowest-numbered unit with an interrupt
	reg [2:0] first; reg any;
	always @* begin
		first = 0; any = 0;
		for (int i = 7; i >= 0; i--) if (u_irq[i]) begin first = i[2:0]; any = 1; end
	end

	assign dok = sel & (st == RESP) & r_ok;
	assign den = sel & (st == RESP) & r_en;
	assign ddt = (sel & rf & (st == RESP) & r_ok) ? r_dt : 16'd0;

	wire zwzg = zg & zw;
	assign din = zwzg;
	assign ddt_int = zwzg ? {11'd0, CHAN, 1'b0} : 16'd0;

	always @(posedge clk) begin
		u_stb <= 0;
		u_ack <= 0;

		case (st)
			IDLE: if (sel) begin
				r_ok <= 0; r_en <= 0; r_dt <= 0;
				if (chan_cmd) begin
					r_ok <= 1;
					if (rf && cmd == 6'b000010) begin      // interrupt specification
						if (rep) begin
							r_dt <= {u_spec[rep_dev], rep_dev, 5'd0};
							u_ack[rep_dev] <= 1;
							rep <= 0;
						end
					end
					st <= RESP;
				end else begin
					u_stb <= 1; u_in <= rf; u_num <= rad[8:10]; u_cmd <= cmd; u_wdata <= rdt;
					st <= UNIT;
				end
			end
			UNIT:  st <= UNIT2;
			UNIT2: begin
				r_ok <= u_ok[u_num]; r_en <= u_en[u_num]; r_dt <= u_rdata[u_num];
				st <= RESP;
			end
			RESP: if (~sel) st <= IDLE;
			default: st <= IDLE;
		endcase

		// interrupt reporting: one at a time, the next one after the specification is read
		if (!rep && !send && any && !u_ack && st == IDLE && !sel) begin
			rep <= 1; rep_dev <= first; send <= 1; zg <= 1;
		end
		if (send && zwzg && rok) begin zg <= 0; end
		if (send && !zg && !rok) send <= 0;

		if (reset) begin
			st <= IDLE; rep <= 0; send <= 0; zg <= 0;
		end
	end
endmodule
