// MERA-400 for MiSTer: keeps the 128-byte sectors of the 8" floppies in disk image files
// on the SD card (MiSTer reads and writes them in blocks of 512 bytes = 4 sectors).
// License: GPL-2.0 or later.
module floppy_sd
(
	input             clk,

	// from uzfx.sv
	input             s_rd, s_wr, s_prep,
	input       [1:0] s_drive,
	input      [10:0] s_lsn,
	output reg        s_done,
	output reg  [1:0] s_err,
	input       [6:0] b_addr,
	input             b_we,
	input       [7:0] b_wdata,
	output reg  [7:0] b_rdata,

	// MiSTer disk images
	input       [3:0] img_mounted,
	input             img_readonly,
	input      [63:0] img_size,
	output reg [31:0] sd_lba,
	output reg  [3:0] sd_rd, sd_wr,
	input       [3:0] sd_ack,
	input       [8:0] sd_buff_addr,
	input       [7:0] sd_buff_dout,
	output reg  [7:0] sd_buff_din,
	input             sd_buff_wr,
	output            busy
);
	reg [3:0] present, readonly;
	reg       valid;                  // blk holds block "lba" of drive "drv"
	reg [1:0] drv, off;
	reg [8:0] lba;

	wire [7:0] qa, qb;
	dpram #(.AW(9), .DW(8)) BLK
	(
		.clk(clk),
		.a_addr({off, b_addr}), .a_din(b_wdata), .a_we(b_we), .a_dout(qa),
		.b_addr(sd_buff_addr), .b_din(sd_buff_dout), .b_we(sd_buff_wr & (|sd_ack)), .b_dout(qb)
	);
	always @* begin b_rdata = qa; sd_buff_din = qb; end

	localparam IDLE = 2'd0, START = 2'd1, WAIT = 2'd2, WRITE = 2'd3;
	reg [1:0] st = IDLE;
	reg       writing, then_write;
	wire      ack = |sd_ack;
	assign busy = st != IDLE;

	always @(posedge clk) begin
		s_done <= 0;
		for (int i = 0; i < 4; i++) if (img_mounted[i]) begin
			present[i] <= |img_size; readonly[i] <= img_readonly;
			if (drv == i[1:0]) valid <= 0;
		end

		case (st)
			IDLE: if (s_rd | s_prep | s_wr) begin
				off <= s_lsn[1:0];
				if (!present[s_drive]) begin s_done <= 1; s_err <= 2'd1; end
				else if (s_wr && readonly[s_drive]) begin s_done <= 1; s_err <= 2'd3; end
				else if (s_wr) begin
					// the block was loaded when the buffer was opened for writing
					sd_lba <= {23'd0, s_lsn[10:2]}; sd_wr[s_drive] <= 1; writing <= 1; st <= START;
				end else if (valid && drv == s_drive && lba == s_lsn[10:2]) begin s_done <= 1; s_err <= 2'd0; end
				else begin
					valid <= 0; drv <= s_drive; lba <= s_lsn[10:2];
					sd_lba <= {23'd0, s_lsn[10:2]}; sd_rd[s_drive] <= 1; writing <= 0; st <= START;
				end
			end
			START: if (ack) begin sd_rd <= 0; sd_wr <= 0; st <= WAIT; end
			WAIT: if (!ack) begin
				if (!writing) valid <= 1;
				s_done <= 1; s_err <= 2'd0; st <= IDLE;
			end
			default: st <= IDLE;
		endcase
	end
endmodule
