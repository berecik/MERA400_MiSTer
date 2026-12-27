// MERA-400 for MiSTer: PC keyboard -> terminal characters and control panel keys.
// License: GPL-2.0 or later.
//
// F1 moves the keyboard between the terminal (typing) and the panel. With the keyboard on the
// panel, or with Alt held down while typing: Q W E R T Y U I move data keys 0-7 and
// A S D F G H J K data keys 8-15, the arrows turn the register selector, C = CLOCK,
// N = STOP*N, Backspace puts all data keys down, M takes the address of the memory monitor from
// the data keys, comma and full stop move it 16 words back and forward.
// Always: F2 START/STOP, F3 STEP, F4 MODE, F5 CLEAR, F6 LOAD, F7 FETCH, F8 STORE,
// F9 CYCLE, F10 BIN, F11 OPRQ; Page Up, Page Down and the mouse wheel move the terminal text.
module keyboard
(
	input            clk,
	input            reset,
	input     [10:0] ps2_key,     // MiSTer: [10] toggles on an event, [9] pressed, [8] extended, [7:0] code
	input            wheel_stb,   // the mouse wheel has moved
	input signed [7:0] wheel,     // by this much; MiSTer gives a negative number when the wheel is turned away from the user

	output reg signed [7:0] scroll,   // terminal text: lines back (+) or forward (-)
	output reg       scroll_stb,
	output reg       scroll_home,     // back to the newest text

	output reg [7:0] ch_out,       // to the terminal line
	output reg       char_stb,

	output reg       focus,       // keyboard is on the panel
	output           help,        // on the panel now (F1 or Alt): the panel shows its keys
	output reg [15:0] mon_addr,   // first word of the memory monitor
	output reg [3:0] fn,
	output reg       fn_v,
	output reg       fn_trig,
	output reg [15:0] keys,
	output reg       keys_trig,
	output reg [3:0] rotary,
	output reg       rotary_trig,
	input     [15:0] keys_cur,    // what the machine holds now
	input      [3:0] rotary_cur,
	input            work,        // current START position (RUN lamp is not enough: WAIT, STOP)
	input            mode, clock_on
);
	reg old, shift_l, shift_r, ctrl, alt_l, alt_r, caps = 1;
	wire panel = focus | alt_l | alt_r;
	assign help = panel;

	reg [4:0] sw;         // data key moved by this key: 16 = none
	always @* case (code)
		8'h15: sw = 0;  8'h1D: sw = 1;  8'h24: sw = 2;  8'h2D: sw = 3;    // Q W E R
		8'h2C: sw = 4;  8'h35: sw = 5;  8'h3C: sw = 6;  8'h43: sw = 7;    // T Y U I
		8'h1C: sw = 8;  8'h1B: sw = 9;  8'h23: sw = 10; 8'h2B: sw = 11;   // A S D F
		8'h34: sw = 12; 8'h33: sw = 13; 8'h3B: sw = 14; 8'h42: sw = 15;   // G H J K
		default: sw = 16;
	endcase
	wire shift = shift_l | shift_r;
	wire pressed = ps2_key[9], ext = ps2_key[8];
	wire [7:0] code = ps2_key[7:0];

	reg [7:0] lo, hi;     // character without and with Shift
	reg letter;
	always @* begin
		lo = 0; hi = 0; letter = 0;
		case (code)
			8'h1C: begin lo = "a"; letter = 1; end  8'h32: begin lo = "b"; letter = 1; end
			8'h21: begin lo = "c"; letter = 1; end  8'h23: begin lo = "d"; letter = 1; end
			8'h24: begin lo = "e"; letter = 1; end  8'h2B: begin lo = "f"; letter = 1; end
			8'h34: begin lo = "g"; letter = 1; end  8'h33: begin lo = "h"; letter = 1; end
			8'h43: begin lo = "i"; letter = 1; end  8'h3B: begin lo = "j"; letter = 1; end
			8'h42: begin lo = "k"; letter = 1; end  8'h4B: begin lo = "l"; letter = 1; end
			8'h3A: begin lo = "m"; letter = 1; end  8'h31: begin lo = "n"; letter = 1; end
			8'h44: begin lo = "o"; letter = 1; end  8'h4D: begin lo = "p"; letter = 1; end
			8'h15: begin lo = "q"; letter = 1; end  8'h2D: begin lo = "r"; letter = 1; end
			8'h1B: begin lo = "s"; letter = 1; end  8'h2C: begin lo = "t"; letter = 1; end
			8'h3C: begin lo = "u"; letter = 1; end  8'h2A: begin lo = "v"; letter = 1; end
			8'h1D: begin lo = "w"; letter = 1; end  8'h22: begin lo = "x"; letter = 1; end
			8'h35: begin lo = "y"; letter = 1; end  8'h1A: begin lo = "z"; letter = 1; end
			8'h45: begin lo = "0"; hi = ")"; end    8'h16: begin lo = "1"; hi = "!"; end
			8'h1E: begin lo = "2"; hi = "@"; end    8'h26: begin lo = "3"; hi = "#"; end
			8'h25: begin lo = "4"; hi = "$"; end    8'h2E: begin lo = "5"; hi = "%"; end
			8'h36: begin lo = "6"; hi = "^"; end    8'h3D: begin lo = "7"; hi = "&"; end
			8'h3E: begin lo = "8"; hi = "*"; end    8'h46: begin lo = "9"; hi = "("; end
			8'h0E: begin lo = "`"; hi = "~"; end    8'h4E: begin lo = "-"; hi = "_"; end
			8'h55: begin lo = "="; hi = "+"; end    8'h54: begin lo = "["; hi = "{"; end
			8'h5B: begin lo = "]"; hi = "}"; end    8'h5D: begin lo = 8'h5C; hi = "|"; end
			8'h4C: begin lo = ";"; hi = ":"; end    8'h52: begin lo = "'"; hi = 8'h22; end
			8'h41: begin lo = ","; hi = "<"; end    8'h49: begin lo = "."; hi = ">"; end
			8'h4A: begin lo = "/"; hi = "?"; end    8'h29: begin lo = " "; hi = " "; end
			8'h5A: begin lo = 8'h0D; hi = 8'h0D; end   // Enter
			8'h66: begin lo = 8'h08; hi = 8'h08; end   // Backspace
			8'h0D: begin lo = 8'h09; hi = 8'h09; end   // Tab
			8'h76: begin lo = 8'h1B; hi = 8'h1B; end   // Esc
			8'h71: begin lo = 8'h7F; hi = 8'h7F; end   // Delete (also keypad .)
			default: ;
		endcase
		if (letter) hi = lo ^ 8'h20;
	end

	wire [7:0] plain = (letter ? (shift ^ caps) : shift) ? hi : lo;
	wire [7:0] ascii = ctrl && plain >= 8'h40 ? {3'b000, plain[4:0]} : plain;

	task key(input [3:0] k, input v);
		begin fn <= k; fn_v <= v; fn_trig <= 1; end
	endtask

	always @(posedge clk) begin
		char_stb <= 0; fn_trig <= 0; keys_trig <= 0; rotary_trig <= 0; scroll_stb <= 0; scroll_home <= 0;
		if (wheel_stb && wheel != 0) begin scroll <= wheel[7] ? 8'sd3 : -8'sd3; scroll_stb <= 1; end
		old <= ps2_key[10];
		if (old != ps2_key[10]) begin
			case (code)
				8'h12: if (!ext) shift_l <= pressed;
				8'h59: shift_r <= pressed;
				8'h14: ctrl <= pressed;
				8'h11: if (ext) alt_r <= pressed; else alt_l <= pressed;
				default: ;
			endcase
			if (pressed) begin
				case (code)
					8'h58: caps <= ~caps;
					8'h05: focus <= ~focus;          // F1
					8'h06: key(4'd0, ~work);         // F2 START/STOP
					8'h04: key(4'd4, 1'b1);          // F3 STEP
					8'h0C: key(4'd1, ~mode);         // F4 MODE
					8'h03: key(4'd11, 1'b1);         // F5 CLEAR
					8'h0B: key(4'd8, 1'b1);          // F6 LOAD
					8'h83: key(4'd5, 1'b1);          // F7 FETCH
					8'h0A: key(4'd6, 1'b1);          // F8 STORE
					8'h01: key(4'd7, 1'b1);          // F9 CYCLE
					8'h09: key(4'd9, 1'b1);          // F10 BIN
					8'h78: key(4'd10, 1'b1);         // F11 OPRQ
					default:
						if (ext && code == 8'h7D) begin scroll <= 8'sd12; scroll_stb <= 1; end          // Page Up
						else if (ext && code == 8'h7A) begin scroll <= -8'sd12; scroll_stb <= 1; end    // Page Down
						else if (!panel) begin
							if (ascii != 0 && !(ext && code != 8'h5A && code != 8'h4A && code != 8'h71)) begin ch_out <= ascii; char_stb <= 1; scroll_home <= 1; end
						end else begin
							if (ext && (code == 8'h6B || code == 8'h72)) begin rotary <= rotary_cur == 0 ? 4'd14 : rotary_cur - 1'd1; rotary_trig <= 1; end
							else if (ext && (code == 8'h74 || code == 8'h75)) begin rotary <= rotary_cur >= 14 ? 4'd0 : rotary_cur + 1'd1; rotary_trig <= 1; end
							else if (!ext && !sw[4]) begin keys <= keys_cur ^ (16'h8000 >> sw[3:0]); keys_trig <= 1; end
							else if (code == 8'h66) begin keys <= 0; keys_trig <= 1; end
							else if (lo == "c") key(4'd2, ~clock_on);
							else if (lo == "m") mon_addr <= keys_cur;
							else if (lo == ",") mon_addr <= mon_addr - 16'd16;
							else if (lo == ".") mon_addr <= mon_addr + 16'd16;
							else if (lo == "n") key(4'd3, 1'b1);
						end
				endcase
			end
		end
		if (reset) begin focus <= 0; shift_l <= 0; shift_r <= 0; ctrl <= 0; alt_l <= 0; alt_r <= 0; mon_addr <= 0; end
	end
endmodule
