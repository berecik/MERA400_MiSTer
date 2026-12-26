// MERA-400 for MiSTer: UZ-DAT serial terminal controller of the character channel.
// Behaviour follows the em400 emulator (io/cchar/uzdat.c). License: GPL-2.0 or later.
module uzdat #(parameter CLK_HZ = 50_000_000)
(
	input         clk,
	input         reset,       // interface CL

	input         stb, cin,    // command strobe; 1 = IN
	input   [5:0] cmd,
	input  [15:0] wdata,
	output reg    ok, en,
	output reg [15:0] rdata,
	output        irq,
	output  [7:0] spec,
	input         ack,

	// terminal
	output reg [7:0] tx_data,
	output reg       tx_stb,
	input            tx_done,   // one clock: the character has left
	input      [7:0] rx_data,
	input            rx_stb
);
	localparam ST_OFF = 2'd0, ST_OK = 2'd1, ST_EN = 2'd2;
	localparam D_NONE = 2'd0, D_IN = 2'd1, D_OUT = 2'd2;
	localparam I_NONE = 3'd0, I_READY = 3'd1, I_SLOW = 3'd5;
	localparam SWITCH = CLK_HZ / 500;    // 2 ms to turn the line around

	reg [1:0] state, dir, dir_req;
	reg [2:0] intspec;
	reg       en_detach, busy, rd_ready;
	reg [7:0] buf_rd;
	reg [$clog2(SWITCH+1)-1:0] sw_cnt;
	reg       sw_run;

	assign irq  = intspec != I_NONE;
	assign spec = {5'd0, intspec};

	// READY is gone once nothing holds it up
	wire outdate = (intspec == I_READY) && !(en_detach && !busy);

	always @(posedge clk) begin
		tx_stb <= 0;
		if (stb) begin ok <= 0; en <= 0; rdata <= 0; end

		if (rx_stb && dir == D_IN && state != ST_OFF) begin
			if (rd_ready) intspec <= I_SLOW;
			else if (state == ST_EN) intspec <= I_READY;
			buf_rd <= rx_data;
			rd_ready <= 1;
		end

		if (tx_done) begin
			busy <= 0;
			if ((state == ST_EN && dir == D_OUT) || en_detach) intspec <= I_READY;
		end

		if (sw_run) begin
			if (sw_cnt) sw_cnt <= sw_cnt - 1'd1;
			else begin
				sw_run <= 0;
				if (dir_req == D_OUT) begin
					dir <= D_OUT;
					if (state == ST_EN) intspec <= I_READY;
				end
			end
		end

		if (ack) begin intspec <= I_NONE; state <= ST_OK; en_detach <= 0; end

		if (stb) begin
			if (cin) case (cmd)
				6'b100000: ok <= 1;                          // device present
				6'b101000: begin                             // read
					dir <= D_IN; dir_req <= D_IN;
					if (rd_ready) begin
						rdata <= {8'd0, buf_rd};
						rd_ready <= 0; state <= ST_OK;
						if (outdate) intspec <= I_NONE;
						ok <= 1;
					end else begin
						state <= ST_EN; en <= 1;
					end
				end
				default: ;
			endcase
			else case (cmd)
				6'b100000: begin                             // reset
					state <= ST_OFF; en_detach <= 0; dir <= D_NONE; dir_req <= D_NONE;
					busy <= 0; rd_ready <= 0; intspec <= I_NONE; sw_run <= 0;
					ok <= 1;
				end
				6'b101000: begin                             // detach
					if (!busy) begin
						state <= ST_OFF; en_detach <= 0; dir <= D_NONE; dir_req <= D_NONE;
						rd_ready <= 0; intspec <= I_NONE;
						ok <= 1;
					end else begin
						en_detach <= 1; en <= 1;
					end
				end
				6'b110000: begin                             // write
					dir_req <= D_OUT;
					if (!busy && dir == D_OUT) begin
						state <= ST_OK;
						tx_data <= wdata[7:0]; tx_stb <= 1; busy <= 1;
						if (outdate) intspec <= I_NONE;
						ok <= 1;
					end else begin
						if (dir != D_OUT && !sw_run) begin sw_run <= 1; sw_cnt <= SWITCH[$clog2(SWITCH+1)-1:0]; end
						state <= ST_EN; en <= 1;
					end
				end
				default: ;
			endcase
		end

		if (reset) begin
			state <= ST_OFF; en_detach <= 0; dir <= D_NONE; dir_req <= D_NONE;
			busy <= 0; rd_ready <= 0; intspec <= I_NONE; sw_run <= 0;
		end
	end
endmodule
