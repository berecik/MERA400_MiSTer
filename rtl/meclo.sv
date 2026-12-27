// MERA-400 for MiSTer: MECLO-400 real-time clock (Amepol) of the character channel.
// Behaviour follows the em400 emulator (io/cchar/meclo.c). License: GPL-2.0 or later.
//
// The clock keeps month, day, hour, minute and second (no year) and is read with IN only:
//   command bit 5: read the next byte of the PROM (256 bytes, the driver that CROOK-5 loads)
//   otherwise the "buttons": bit 4 = 0 sets hours (or the date), bit 3 = 0 sets minutes,
//   bit 2 shows the date, bit 1 shows seconds, bit 0 enables the 2 Hz interrupt.
// A read gives what the display shows: bit 0 of the word set = time (hours, minutes in BCD),
// clear = date (month, day) or seconds. The display follows the buttons a few milliseconds late.
//
// The time comes from the MiSTer (its RTC board or the network): rtc[64] changes when rtc[63:0] is new.
module meclo #(parameter CLK_HZ = 50_000_000)
(
	input         clk,
	input         reset,       // interface CL
	input         present,

	input         stb, cin,    // command strobe; 1 = IN
	input   [5:0] cmd,
	output reg    ok, en,
	output reg [15:0] rdata,
	output        irq,
	output  [7:0] spec,
	input         ack,

	input  [64:0] rtc,         // seconds, minutes, hours, day, month, year, weekday: a BCD byte each

	input   [7:0] prom_addr,   // PROM contents
	input   [7:0] prom_din,
	input         prom_we
);
	localparam TICK = CLK_HZ / 2;                 // 2 Hz
	localparam DISP = CLK_HZ / 125;               // 8 ms: the display follows
	localparam LONG = CLK_HZ / 4 * 5;             // 1.25 s: seconds appear, the date goes away

	reg  [7:0] prom [256];
	reg  [7:0] prom_pos, prom_q;
	always @(posedge clk) begin
		if (prom_we) prom[prom_addr] <= prom_din;
		prom_q <= prom[prom_pos];
	end

	reg  [7:0] month = 8'h01, day = 8'h01, hour = 0, minute = 0, second = 0;   // BCD
	reg        hs, ms, dr, tr, irq_en, has_int;
	reg        cycle_seconds, seconds_read, seconds_advance, stopped, keep_date;
	reg [15:0] display;
	reg        old_rtc;
	reg  [1:0] phase;

	reg [$clog2(TICK+1)-1:0] tick_cnt;
	reg [$clog2(DISP+1)-1:0] disp_cnt;
	reg [$clog2(LONG+1)-1:0] sec_cnt, keep_cnt;
	reg        disp_run, sec_run, keep_run;

	assign irq  = has_int & present;
	assign spec = 8'd0;

	function [7:0] inc(input [7:0] v);
		inc = (v[3:0] == 4'd9) ? {v[7:4] + 4'd1, 4'd0} : v + 8'd1;
	endfunction

	reg [7:0] mdays;                              // February always has 29 days
	always @* case (month)
		8'h02: mdays = 8'h29;
		8'h04, 8'h06, 8'h09, 8'h11: mdays = 8'h30;
		default: mdays = 8'h31;
	endcase

	wire day_last = day >= mdays, month_last = month >= 8'h12;

	always @(posedge clk) begin
		ok <= 0; en <= 0;

		// ---- 2 Hz: the buttons held down set the clock, then the clock goes on
		tick_cnt <= tick_cnt + 1'd1;
		if (tick_cnt == TICK - 1) begin tick_cnt <= 0; phase <= 2'd1; end
		case (phase)
			2'd1: begin
				if (cycle_seconds) seconds_read <= ~seconds_read;
				if (hs) begin
					if (dr) begin
						if (tr) day <= day_last ? 8'h01 : inc(day);
						else month <= month_last ? 8'h01 : inc(month);
					end else hour <= (hour >= 8'h23) ? 8'h00 : inc(hour);
				end
				if (ms) minute <= (minute >= 8'h59) ? 8'h00 : inc(minute);
				phase <= 2'd2;
			end
			2'd2: begin
				if (!stopped) begin
					seconds_advance <= ~seconds_advance;
					if (seconds_advance) begin
						second <= inc(second);
						if (second >= 8'h59) begin
							second <= 0; minute <= inc(minute);
							if (minute >= 8'h59) begin
								minute <= 0; hour <= inc(hour);
								if (hour >= 8'h23) begin
									hour <= 0; day <= inc(day);
									if (day_last) begin
										day <= 8'h01; month <= month_last ? 8'h01 : inc(month);
									end
								end
							end
						end
					end
				end
				has_int <= irq_en;
				disp_run <= 1;
				phase <= 2'd0;
			end
			default: ;
		endcase

		// ---- the time of the MiSTer
		old_rtc <= rtc[64];
		if (old_rtc != rtc[64]) begin
			second <= rtc[7:0]; minute <= rtc[15:8]; hour <= rtc[23:16]; day <= rtc[31:24]; month <= rtc[39:32];
			tick_cnt <= 0; phase <= 0; seconds_advance <= 0;
		end

		// ---- timers
		if (disp_run) begin
			disp_cnt <= disp_cnt + 1'd1;
			if (disp_cnt == DISP - 1) begin
				disp_cnt <= 0; disp_run <= 0;
				display <= (dr | keep_date) ? {month, day} : seconds_read ? {8'd0, second} : {1'b1, hour[6:0], minute};
			end
		end
		if (sec_run) begin
			sec_cnt <= sec_cnt + 1'd1;
			if (sec_cnt == LONG - 1) begin sec_cnt <= 0; sec_run <= 0; seconds_read <= 1; cycle_seconds <= 1; end
		end
		if (keep_run) begin
			keep_cnt <= keep_cnt + 1'd1;
			if (keep_cnt == LONG - 1) begin keep_cnt <= 0; keep_run <= 0; keep_date <= 0; disp_run <= 1; end
		end

		// ---- commands
		if (ack) has_int <= 0;
		if (stb & cin & present) begin
			ok <= 1;
			if (cmd[5]) begin
				rdata <= {8'd0, prom_q};
				prom_pos <= prom_pos + 8'd1;
			end else begin
				rdata <= display;
				hs <= ~cmd[4]; ms <= ~cmd[3]; dr <= cmd[2]; tr <= cmd[1]; irq_en <= cmd[0];
				if (cmd[1]) begin
					if (!cmd[2] && !cycle_seconds) sec_run <= 1;
					stopped <= 0;
				end else begin
					seconds_read <= 0; cycle_seconds <= 0;
				end
				if (!cmd[3]) begin stopped <= 1; second <= 0; end
				if (cmd[2] && !cmd[1]) begin keep_date <= 1; keep_run <= 1; end
				disp_run <= 1;
			end
		end

		// the device is reset, the clock goes on
		if (reset) begin
			prom_pos <= 0;
			hs <= 0; ms <= 0; dr <= 0; tr <= 0; irq_en <= 0; has_int <= 0;
			seconds_read <= 0; cycle_seconds <= 0; stopped <= 0;
		end
	end
endmodule
