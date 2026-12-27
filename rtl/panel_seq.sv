// MERA-400 for MiSTer: presses control panel keys for the user: after a reset, around
// program loading, and to boot from a floppy. Otherwise passes the keyboard through.
// License: GPL-2.0 or later.
module panel_seq
(
	input             clk,
	input             reset,          // held: nothing happens; released: STOP, CLEAR, CLOCK
	input             load_begin,     // one clock: a program is going to be written to memory
	input             load_end,       // one clock: done
	input             autostart,      // START after load_end
	input             clock_on,       // timer interrupts on after a reset
	input             mx16,           // MX-16: after a reset start the program in the MEGA PROM (IC = F000), timer on
	input             boot,           // one clock: boot from the device whose READ command is boot_ic
	input      [15:0] boot_ic,
	input             stopped,        // CPU is in the STOP state

	// from the keyboard
	input       [3:0] kb_fn, input kb_fn_v, input kb_fn_trig,
	input      [15:0] kb_keys, input kb_keys_trig,
	input       [3:0] kb_rotary, input kb_rotary_trig,

	// to the machine
	output reg  [3:0] fn, output reg fn_v, output reg fn_trig,
	output reg [15:0] keys, output reg keys_trig,
	output reg  [3:0] rotary, output reg rotary_trig,
	output reg        work            // position of the START key
);
	localparam P_IDLE = 5'd0, P_RESET = 5'd1, P_LOAD = 5'd5, P_START = 5'd8, P_BOOT = 5'd12, P_MX16 = 5'd25;
	reg  [4:0] pc = P_RESET;
	reg [11:0] gap;
	reg [26:0] timeout;
	reg        want_boot, want_load, want_start;

	task press(input [3:0] k, input v);
		begin
			fn <= k; fn_v <= v; fn_trig <= 1; gap <= 12'hfff; pc <= pc + 1'd1;
			if (k == 0) work <= v;
		end
	endtask

	always @(posedge clk) begin
		fn_trig <= 0; keys_trig <= 0; rotary_trig <= 0;
		if (gap != 0) gap <= gap - 1'd1;
		if (timeout != 0) timeout <= timeout - 1'd1;
		if (boot) want_boot <= 1;
		if (load_begin) want_load <= 1;
		if (load_end & autostart) want_start <= 1;

		if (gap == 0) case (pc)
			P_IDLE: begin
				if (want_load)       begin want_load <= 0; pc <= P_LOAD; end
				else if (want_start) begin want_start <= 0; pc <= P_START; end
				else if (want_boot)  begin want_boot <= 0; pc <= P_BOOT; end
				else begin
					if (kb_fn_trig) begin fn <= kb_fn; fn_v <= kb_fn_v; fn_trig <= 1; if (kb_fn == 0) work <= kb_fn_v; end
					if (kb_keys_trig) begin keys <= kb_keys; keys_trig <= 1; end
					if (kb_rotary_trig) begin rotary <= kb_rotary; rotary_trig <= 1; end
				end
			end
			// after reset
			5'd1: press(4'd0, 1'b0);      // STOP
			5'd2: press(4'd11, 1'b1);     // CLEAR
			5'd3: press(4'd2, clock_on | mx16);  // CLOCK
			5'd4: pc <= mx16 ? P_MX16 : P_IDLE;
			// before loading a program
			5'd5: press(4'd0, 1'b0);
			5'd6: press(4'd11, 1'b1);
			5'd7: pc <= P_IDLE;
			// after loading: IC := 0 (CLEAR leaves IC as it was), START
			5'd8: begin rotary <= 4'd8; rotary_trig <= 1; keys <= 16'd0; keys_trig <= 1; gap <= 12'hfff; pc <= pc + 1'd1; end
			5'd9: press(4'd8, 1'b1);      // LOAD
			5'd10: press(4'd0, 1'b1);     // START
			5'd11: pc <= P_IDLE;
			// boot: AR := 0 (CLEAR leaves AR as it was, and the loader writes from AR), IC := READ command of
			// the device, BIN, wait for the loader to finish, CLEAR, IC := 0, START
			5'd12: press(4'd0, 1'b0);
			5'd13: press(4'd11, 1'b1);
			5'd14: begin rotary <= 4'd10; rotary_trig <= 1; keys <= 16'd0; keys_trig <= 1; gap <= 12'hfff; pc <= pc + 1'd1; end
			5'd15: press(4'd8, 1'b1);     // LOAD: AR = 0
			5'd16: begin rotary <= 4'd8; rotary_trig <= 1; keys <= boot_ic; keys_trig <= 1; gap <= 12'hfff; pc <= pc + 1'd1; end
			5'd17: press(4'd8, 1'b1);     // LOAD: IC = READ command
			5'd18: begin press(4'd9, 1'b1); timeout <= 27'd100_000_000; end   // BIN
			5'd19: if (!stopped || timeout == 0) begin pc <= pc + 1'd1; timeout <= ~27'd0; end
			5'd20: if (stopped) pc <= pc + 1'd1; else if (timeout == 0) pc <= P_IDLE;
			5'd21: press(4'd11, 1'b1);    // CLEAR
			5'd22: begin keys <= 16'd0; keys_trig <= 1; gap <= 12'hfff; pc <= pc + 1'd1; end
			5'd23: press(4'd8, 1'b1);     // LOAD: IC = 0, where the loaded program starts
			5'd24: begin press(4'd0, 1'b1); pc <= P_IDLE; end   // START
			// MX-16 power-on: IC := F000 (MEGA PROM), START
			5'd25: begin rotary <= 4'd8; rotary_trig <= 1; keys <= 16'hf000; keys_trig <= 1; gap <= 12'hfff; pc <= pc + 1'd1; end
			5'd26: press(4'd8, 1'b1);     // LOAD
			5'd27: begin keys <= 16'd0; keys_trig <= 1; gap <= 12'hfff; pc <= pc + 1'd1; end
			5'd28: begin press(4'd0, 1'b1); pc <= P_IDLE; end   // START
			default: pc <= P_IDLE;
		endcase

		if (reset) begin pc <= P_RESET; gap <= 12'hfff; want_boot <= 0; want_load <= 0; want_start <= 0; end
	end
endmodule
