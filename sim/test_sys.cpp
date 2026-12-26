// Whole machine with terminal and keyboard. Loads a program (or boots a floppy), types text,
// saves the screen as PPM files.
// usage: test_sys [-bin program.bin] [-floppy image] [-boot] [-dev N] [-ms N] [-type "text"] [-keys "F2 ..."] [-shot file.ppm] [-clock]
#include "Vsim_top.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include <map>

static Vsim_top *top;
static unsigned long long cycles;
static std::vector<unsigned char> disk[4];
static unsigned char fbuf[128];
static int f_wait, f_op, f_drive, f_lsn;
static unsigned char frame[480][640][3];
static int px, py; static bool frame_done;
static std::string out_text;

static void tick()
{
	top->s_done = 0;
	if (f_wait && !--f_wait) {
		top->s_done = 1; top->s_err = 0;
		if (disk[f_drive].empty()) top->s_err = f_op == 3 ? 0 : 1;
		else if (f_op == 1) memcpy(fbuf, &disk[f_drive][f_lsn * 128], 128);
		else if (f_op == 2) memcpy(&disk[f_drive][f_lsn * 128], fbuf, 128);
	}
	top->clk = 1; top->eval();
	if (top->b_we) fbuf[top->b_addr] = top->b_wdata;
	top->b_rdata = fbuf[top->b_addr];
	if (top->s_rd | top->s_wr | top->s_prep) { f_op = top->s_rd ? 1 : top->s_wr ? 2 : 3; f_drive = top->s_drive; f_lsn = top->s_lsn; f_wait = 5000; if (getenv("TRACE")) fprintf(stderr, "%llu floppy op %d drive %d sector %d\n", cycles, f_op, f_drive, f_lsn); }
	if (top->tx_stb) out_text += (char)(top->tx_data & 127);
	if (top->ce_pix) {       // the outputs changed on this clock edge: one pixel
		static bool old_vs, old_hb;
		if (top->vsync && !old_vs) { py = -1; frame_done = true; }
		if (!top->vblank && !top->hblank) { if (py >= 0 && py < 480 && px < 640) { frame[py][px][0] = top->r; frame[py][px][1] = top->g; frame[py][px][2] = top->b; } px++; }
		if (top->hblank && !old_hb) { if (!top->vblank) py = py < 0 ? 0 : py + 1; px = 0; }
		if (top->vblank && py > 0 && py < 9999 && top->hblank && !old_hb && py >= 480) py = 10000;
		old_vs = top->vsync; old_hb = top->hblank;
	}
	if (getenv("TRACE")) { static int old = -1; int v = top->indicators; if (v != old) { static int n; if (n++ < 400) fprintf(stderr, "%llu ind %03x leds %04x\n", cycles, top->indicators, top->leds); old = v; } }
	top->clk = 0; top->eval();
	cycles++;
}
static void run(long long n) { while (n--) tick(); }
static void ms(int n) { run(50000LL * n); }
static void key(int code, bool ext = false)
{
	top->ps2_key = (top->ps2_key ^ 0x400) & 0x400 | 0x200 | (ext ? 0x100 : 0) | code; ms(2);
	top->ps2_key = (top->ps2_key ^ 0x400) & 0x400 | (ext ? 0x100 : 0) | code; ms(2);
}
static void shot(const char *name)
{
	frame_done = false; while (!frame_done) tick(); frame_done = false; while (!frame_done) tick();
	FILE *f = fopen(name, "wb"); fprintf(f, "P6 640 480 255\n"); fwrite(frame, 1, sizeof frame, f); fclose(f);
}
static void type(const char *s)
{
	static const char *plain = "abcdefghijklmnopqrstuvwxyz0123456789 \r-=[];',./\b\x7f";
	static const int codes[] = {0x1C,0x32,0x21,0x23,0x24,0x2B,0x34,0x33,0x43,0x3B,0x42,0x4B,0x3A,0x31,0x44,0x4D,0x15,0x2D,0x1B,0x2C,0x3C,0x2A,0x1D,0x22,0x35,0x1A,
		0x45,0x16,0x1E,0x26,0x25,0x2E,0x36,0x3D,0x3E,0x46,0x29,0x5A,0x4E,0x55,0x54,0x5B,0x4C,0x52,0x41,0x49,0x4A,0x66,0x71};
	static const char *shifted = ")!@#$%^&*(_+{}:\"<>?"; static const char *base = "0123456789-=[];',./";
	for (; *s; s++) {
		char c = *s == '\n' ? '\r' : *s; bool sh = false;
		if (const char *p = strchr(shifted, c)) { c = base[p - shifted]; sh = true; }
		if (c >= 'A' && c <= 'Z') c += 32;          // Caps Lock is on at the start
		const char *p = strchr(plain, c); if (!p) continue;
		if (sh) { top->ps2_key = (top->ps2_key ^ 0x400) & 0x400 | 0x200 | 0x12; ms(1); }
		key(codes[p - plain]);
		if (sh) { top->ps2_key = (top->ps2_key ^ 0x400) & 0x400 | 0x12; ms(1); }
	}
}

int main(int argc, char **argv)
{
	top = new Vsim_top;
	top->reset = 1; top->term_dev = 4; run(100); top->reset = 0; run(20000);
	static const std::map<std::string, int> fkeys = {{"F1",5},{"F2",6},{"F3",4},{"F4",0xC},{"F5",3},{"F6",0xB},{"F7",0x83},{"F8",0xA},{"F9",1},{"F10",9},{"F11",0x78}};
	for (int i = 1; i < argc; i++) {
		std::string a = argv[i];
		if (a == "-bin") {
			FILE *f = fopen(argv[++i], "rb"); if (!f) { perror(argv[i]); return 2; }
			int hi, lo, ad = 0;
			top->load_begin = 1; tick(); top->load_begin = 0; run(20000);
			while ((hi = fgetc(f)) != EOF && (lo = fgetc(f)) != EOF) { top->ext_addr = ad++; top->ext_din = hi << 8 | lo; top->ext_we = 1; tick(); }
			top->ext_we = 0; fclose(f); run(10); top->load_end = 1; tick(); top->load_end = 0; run(10000);
		} else if (a == "-floppy") {
			disk[0].assign(77 * 26 * 128, 0);
			FILE *f = fopen(argv[++i], "rb"); if (!f) { perror(argv[i]); return 2; }
			fread(disk[0].data(), 1, disk[0].size(), f); fclose(f);
		} else if (a == "-dev") top->term_dev = atoi(argv[++i]);
		else if (a == "-speed") top->speed = atoi(argv[++i]);
		else if (a == "-colour") top->colour = atoi(argv[++i]);
		else if (a == "-boot") { top->boot = 1; tick(); top->boot = 0; }
		else if (a == "-ms") ms(atoi(argv[++i]));
		else if (a == "-type") type(argv[++i]);
		else if (a == "-keys") {      // F-keys, hex digits and < > for the panel
			char *t = strtok(argv[++i], " ");
			for (; t; t = strtok(0, " ")) {
				if (fkeys.count(t)) key(fkeys.at(t));
				else if (!strcmp(t, "<")) key(0x6B, true); else if (!strcmp(t, ">")) key(0x74, true);
				else type(t);
				ms(1);
			}
		} else if (a == "-shot") shot(argv[++i]);
		else if (a == "-text") { fwrite(out_text.data(), 1, out_text.size(), stdout); fflush(stdout); }
	}
	fprintf(stderr, "cycles %llu, indicators %03x, leds %04x\n", cycles, top->indicators, top->leds);
	return 0;
}
