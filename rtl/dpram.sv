// MERA-400 for MiSTer: synchronous memory with two read-write ports on one clock (block RAM).
// License: GPL-2.0 or later.
module dpram #(parameter AW = 16, DW = 16)
(
	input               clk,
	input      [AW-1:0] a_addr,
	input      [DW-1:0] a_din,
	input               a_we,
	output     [DW-1:0] a_dout,
	input      [AW-1:0] b_addr,
	input      [DW-1:0] b_din,
	input               b_we,
	output     [DW-1:0] b_dout
);
`ifdef VERILATOR
	reg [DW-1:0] ram [0:(1<<AW)-1];
	reg [DW-1:0] qa, qb;
	always @(posedge clk) begin
		if (a_we) ram[a_addr] <= a_din;
		if (b_we) ram[b_addr] <= b_din;
		qa <= a_we ? a_din : ram[a_addr];
		qb <= b_we ? b_din : ram[b_addr];
	end
	assign a_dout = qa;
	assign b_dout = qb;
`else
	altsyncram #(
		.operation_mode("BIDIR_DUAL_PORT"), .intended_device_family("Cyclone V"), .lpm_type("altsyncram"),
		.width_a(DW), .widthad_a(AW), .numwords_a(1 << AW), .width_b(DW), .widthad_b(AW), .numwords_b(1 << AW),
		.outdata_reg_a("UNREGISTERED"), .outdata_reg_b("UNREGISTERED"),
		.address_reg_b("CLOCK0"), .indata_reg_b("CLOCK0"), .wrcontrol_wraddress_reg_b("CLOCK0"),
		.clock_enable_input_a("BYPASS"), .clock_enable_input_b("BYPASS"),
		.clock_enable_output_a("BYPASS"), .clock_enable_output_b("BYPASS"),
		.outdata_aclr_a("NONE"), .outdata_aclr_b("NONE"),
		.read_during_write_mode_port_a("NEW_DATA_NO_NBE_READ"), .read_during_write_mode_port_b("NEW_DATA_NO_NBE_READ"),
		.read_during_write_mode_mixed_ports("DONT_CARE"), .power_up_uninitialized("FALSE")
	) ram (
		.clock0(clk),
		.address_a(a_addr), .data_a(a_din), .wren_a(a_we), .q_a(a_dout),
		.address_b(b_addr), .data_b(b_din), .wren_b(b_we), .q_b(b_dout),
		.aclr0(1'b0), .aclr1(1'b0), .addressstall_a(1'b0), .addressstall_b(1'b0),
		.byteena_a(1'b1), .byteena_b(1'b1), .clock1(1'b1), .clocken0(1'b1), .clocken1(1'b1),
		.clocken2(1'b1), .clocken3(1'b1), .eccstatus(), .rden_a(1'b1), .rden_b(1'b1)
	);
`endif
endmodule
