// MERA-400 for MiSTer: local echo. Puts the characters typed on the keyboard on the screen
// between the characters that the machine prints (terminals of the time did this themselves;
// CROOK-5 does not send back what it reads).
// License: GPL-2.0 or later.
module echo
(
	input            clk,
	input            reset,
	input            en,
	// from the machine
	input      [7:0] m_data, input m_stb, output reg m_done,
	// from the keyboard
	input      [7:0] k_data, input k_stb,
	// to the terminal
	output reg [7:0] t_data, output reg t_stb, input t_done
);
	reg [7:0] m_q, k_q;
	reg       m_pend, k_pend, busy, from_m;

	always @(posedge clk) begin
		t_stb <= 0; m_done <= 0;
		if (m_stb) begin m_q <= m_data; m_pend <= 1; end
		if (k_stb & en) begin k_q <= k_data; k_pend <= 1; end
		if (busy) begin
			if (t_done) begin busy <= 0; m_done <= from_m; end
		end else if (m_pend) begin
			t_data <= m_q; t_stb <= 1; busy <= 1; from_m <= 1; m_pend <= 0;
		end else if (k_pend) begin
			t_data <= k_q; t_stb <= 1; busy <= 1; from_m <= 0; k_pend <= 0;
		end
		if (reset) begin m_pend <= 0; k_pend <= 0; busy <= 0; end
	end
endmodule
