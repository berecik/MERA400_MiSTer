// MERA-400 for MiSTer: UZ-FX controller of the character channel with an SP45DE 8" floppy
// unit (4 drives; 77 tracks of 26 sectors of 128 bytes). Behaviour follows the em400
// emulator (io/cchar/uzfx.c, io/dev/sp45de.c). License: GPL-2.0 or later.
//
// The disk itself is outside: this module asks for a sector (number = track*26 + sector-1)
// to be loaded into, or saved from, a 128-byte buffer that it reads and writes byte by byte.
module uzfx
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

	// storage
	output reg        s_rd,    // one clock: load sector s_lsn of drive s_drive into the buffer
	output reg        s_wr,    // one clock: save the buffer to that sector
	output reg        s_prep,  // one clock: the buffer is going to be filled for that sector
	output      [1:0] s_drive,
	output     [10:0] s_lsn,
	input             s_done,  // one clock: finished
	input       [1:0] s_err,   // 0 fine, 1 no disk, 2 sector not found, 3 data error
	output      [6:0] b_addr,  // buffer; b_rdata follows b_addr by one clock
	output reg        b_we,
	output reg  [7:0] b_wdata,
	input       [7:0] b_rdata,
	output            motor
);
	localparam IDLE = 3'd0, SECT_RD = 3'd1, BUF_RD = 3'd2, BUF_RD_CANCEL = 3'd3,
	           BUF_WR_START = 3'd4, BUF_WR_CANCEL = 3'd5, BUF_WR = 3'd6, SECT_WR = 3'd7;
	// interrupts, the most important first
	localparam I_NOT_FOUND = 0, I_CRC = 1, I_BAD = 2, I_HW = 3, I_DISK_END = 4, I_READY = 5;

	reg [2:0] state;
	reg [1:0] drive;
	reg [6:0] track;
	reg [4:0] sector;
	reg [5:0] ints;
	reg       pend_wr, pend_detach;
	reg [6:0] pos;
	reg       kick;            // the worker has something to do in this state
	reg       inflight = 0, abort = 0;
	reg       spinning;

	assign motor   = spinning;
	assign irq     = ints != 0;
	assign spec    = ints[0] ? 8'b11010 : ints[1] ? 8'b01010 : ints[2] ? 8'b10010 :
	                 ints[3] ? 8'b00010 : ints[4] ? 8'b00100 : ints[5] ? 8'b00001 : 8'd0;
	assign s_drive = drive;
	assign s_lsn   = track * 11'd26 + sector - 1'd1;
	assign b_addr  = pos;

	wire addr_ok  = track < 77 && sector >= 1 && sector <= 26;
	wire disk_end = sector == 26 && track == 73;

	task do_reset;
		begin
			drive <= 0; track <= 1; sector <= 1;
			state <= IDLE; pend_wr <= 0; pend_detach <= 0; ints <= 0; pos <= 0; kick <= 0;
			if (inflight) abort <= 1;
			spinning <= 0;
		end
	endtask

	task advance;
		begin
			if (sector >= 26) begin sector <= 1; track <= track + 1'd1; end
			else sector <= sector + 1'd1;
		end
	endtask

	task raise(input [5:0] i);      // report interrupts (nothing to report: leave things alone)
		begin
			if (i != 0) begin ints <= i; pend_detach <= 0; end
		end
	endtask

	function [5:0] err_int(input [1:0] e);
		err_int = e == 2 ? 6'b000001 : e == 3 ? 6'b000010 : 6'b001000;
	endfunction

	task read_done(input [1:0] e);
		begin
			if (e != 0) begin raise({1'b0, disk_end, 4'd0} | err_int(e)); state <= IDLE; end
			else begin raise({1'b1, disk_end, 4'd0}); state <= BUF_RD; end
		end
	endtask

	task write_done(input [1:0] e);
		begin
			if (e != 0) begin raise(err_int(e)); state <= IDLE; end
			else begin
				advance;
				if (pend_detach) raise(6'b100000);
				if (pend_wr) begin state <= BUF_WR_START; pend_wr <= 0; kick <= 1; end
				else state <= IDLE;
			end
		end
	endtask

	always @(posedge clk) begin
		s_rd <= 0; s_wr <= 0; s_prep <= 0; b_we <= 0;
		if (b_we) pos <= pos + 1'd1;                   // a byte has gone into the buffer

		// ---- worker: things that take time ----
		if (inflight) begin
			if (s_done) begin
				inflight <= 0;
				if (abort) begin abort <= 0; end
				else case (state)
					SECT_RD:      read_done(s_err);
					BUF_WR_START: begin raise({1'b1, disk_end, 4'd0}); state <= BUF_WR; pos <= 0; end
					SECT_WR:      write_done(s_err);
					default: ;
				endcase
			end
		end else if (kick) begin
			kick <= 0;
			case (state)
				SECT_RD:
					if (!addr_ok) read_done(2'd2);
					else begin s_rd <= 1; inflight <= 1; pos <= 0; end
				BUF_RD_CANCEL: begin
					pos <= 0; raise(6'b100000); state <= IDLE; advance;
				end
				BUF_WR_START: begin s_prep <= 1; inflight <= 1; end
				BUF_WR_CANCEL: begin         // fill the rest of the sector with zeros, then write it
					kick <= 1;
					if (!b_we) begin b_we <= 1; b_wdata <= 0; end
					else if (pos == 127) begin pend_detach <= 1; state <= SECT_WR; end
				end
				SECT_WR:
					if (!addr_ok) write_done(2'd2);
					else begin s_wr <= 1; inflight <= 1; end
				default: ;
			endcase
		end

		// ---- interrupt specification taken by the channel ----
		if (ack) begin
			if (ints[0])      begin ints[0] <= 0; do_reset; end
			else if (ints[1]) begin ints[1] <= 0; do_reset; end
			else if (ints[2]) begin ints[2] <= 0; do_reset; end
			else if (ints[3]) begin ints[3] <= 0; do_reset; end
			else if (ints[4]) ints[4] <= 0;
			else              ints[5] <= 0;
		end

		// ---- commands ----
		if (stb) begin
			ok <= 0; en <= 0; rdata <= 0;
			if (cin) case (cmd)
				6'b101000: case (state)                    // read
					IDLE: begin state <= SECT_RD; spinning <= 1; kick <= 1; en <= 1; end
					BUF_RD: begin
						rdata <= {8'd0, b_rdata};
						pos <= pos + 1'd1;
						if (pos == 127) begin advance; state <= IDLE; end
						ints <= 0;
						ok <= 1;
					end
					default: en <= 1;
				endcase
				default: ok <= 1;                          // device present, and everything else
			endcase
			else casez (cmd)
				6'b100000: begin do_reset; ok <= 1; end     // reset
				6'b101000: case (state)                    // detach
					IDLE:    begin ints <= 0; ok <= 1; end
					BUF_RD:  begin state <= BUF_RD_CANCEL; kick <= 1; en <= 1; end
					BUF_WR:  begin state <= BUF_WR_CANCEL; kick <= 1; en <= 1; end
					SECT_WR: begin pend_detach <= 1; en <= 1; end
					default: en <= 1;
				endcase
				6'b110000: case (state)                    // write
					IDLE: begin state <= BUF_WR_START; spinning <= 1; kick <= 1; en <= 1; end
					BUF_WR: begin
						b_we <= 1; b_wdata <= wdata[7:0];
						if (pos == 127) begin state <= SECT_WR; kick <= 1; end
						ok <= 1;
					end
					SECT_WR: begin pend_wr <= 1; en <= 1; end
					default: en <= 1;
				endcase
				6'b111??0: begin                           // set the address (for read, write, write+check, bad sector)
					if (state == IDLE) begin
						drive <= {wdata[15], wdata[13]}; track <= wdata[11:5]; sector <= wdata[4:0];
						spinning <= 1;
						ok <= 1;
					end else en <= 1;
				end
				default: ok <= 1;
			endcase
		end

		if (reset) do_reset;
	end
endmodule
