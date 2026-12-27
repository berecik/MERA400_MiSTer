// Whole machine with terminal and keyboard. Loads a program (or boots a floppy), types text,
// saves the screen as PPM files.
// usage: test_sys [-bin program.bin] [-floppy image [-sdfloppy N]] [-boot] [-dev N] [-ms N] [-type "text"] [-keys "F2 ..."] [-shot file.ppm] [-clock]
#include "Vsim_top.h"
#include "Vsim_top___024root.h"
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

// Winchester image, served like MiSTer serves a mounted file
static std::vector<unsigned char> hd;
static int hd_state, hd_pos, hd_wait; static unsigned hd_lba; static bool hd_write;
// MiSTer side of the floppy images (rtl/floppy_sd.sv), used with -sdfloppy: blocks of 512 bytes
static int fs_state, fs_wait, fs_pos, fs_drv, fs_write; static unsigned fs_lba; static int fs_delay = 20;
static void fsd_tick()
{
	top->fsd_buff_wr = 0;
	switch (fs_state) {
	case 0:
		if (top->fsd_rd || top->fsd_wr) {
			int m = top->fsd_rd | top->fsd_wr; fs_drv = m & 1 ? 0 : m & 2 ? 1 : m & 4 ? 2 : 3;
			fs_write = top->fsd_wr != 0; fs_lba = top->fsd_lba; fs_state = 1; fs_wait = fs_delay;
			if (getenv("TRACE")) fprintf(stderr, "sd %s drive %d block %u\n", fs_write ? "write" : "read", fs_drv, fs_lba);
		}
		break;
	case 1:
		if (!--fs_wait) { top->fsd_ack = 1 << fs_drv; fs_pos = 0; fs_state = 2; fs_wait = 2; }
		break;
	case 2: {
		if (--fs_wait) break;
		fs_wait = 2;
		size_t o = (size_t)fs_lba * 512 + fs_pos;
		if (fs_pos < 512) {
			top->fsd_buff_addr = fs_pos;
			if (!fs_write) { top->fsd_buff_dout = o < disk[fs_drv].size() ? disk[fs_drv][o] : 0; top->fsd_buff_wr = 1; fs_pos++; }
			else fs_state = 3;
		} else { top->fsd_ack = 0; fs_state = 0; }
		break; }
	case 3: {
		size_t o = (size_t)fs_lba * 512 + fs_pos;
		if (o < disk[fs_drv].size()) disk[fs_drv][o] = top->fsd_buff_din;
		fs_pos++; fs_state = 2;
		break; }
	}
}
static void hd_tick()
{
	top->hd_buff_wr = 0;
	switch (hd_state) {
	case 0:
		if (top->hd_rd || top->hd_wr) { hd_write = top->hd_wr; hd_lba = top->hd_lba; hd_state = 1; hd_wait = 20; }
		break;
	case 1:
		if (!--hd_wait) { top->hd_ack = 1; hd_pos = 0; hd_state = 2; hd_wait = 2; }
		break;
	case 2: {
		if (--hd_wait) break;
		hd_wait = 2;
		size_t o = (size_t)hd_lba * 512 + hd_pos;
		if (hd_pos < 512) {
			top->hd_buff_addr = hd_pos;
			if (!hd_write) { top->hd_buff_dout = o < hd.size() ? hd[o] : 0; top->hd_buff_wr = 1; hd_pos++; }
			else hd_state = 3;
		} else { top->hd_ack = 0; hd_state = 0; }
		break; }
	case 3: {   // the byte at hd_buff_addr is on hd_buff_din now
		size_t o = (size_t)hd_lba * 512 + hd_pos;
		if (o < hd.size()) hd[o] = top->hd_buff_din;
		hd_pos++; hd_state = 2; hd_wait = 1;
		break; }
	}
}

static void tick()
{
	hd_tick();
	if (top->fsd_en) fsd_tick();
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
	if (top->s_rd | top->s_wr | top->s_prep) { f_op = top->s_rd ? 1 : top->s_wr ? 2 : 3; f_drive = top->s_drive; f_lsn = top->s_lsn; { static int fw = getenv("FWAIT") ? atoi(getenv("FWAIT")) : 5000; f_wait = fw; } if (getenv("TRACE")) fprintf(stderr, "%llu floppy op %d drive %d sector %d\n", cycles, f_op, f_drive, f_lsn); }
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
	if (getenv("TRACEW")) { static int old, n; int w = top->rootp->sim_top__DOT__mera400__DOT__c_dw; if (w && !old && n++ < 60) fprintf(stderr, "%llu write %04x := %04x\n", cycles, top->rootp->sim_top__DOT__mera400__DOT__c_dad, top->rootp->sim_top__DOT__mera400__DOT__c_ddt); old = w; }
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
static int type_gap;      // -gap N: milliseconds between typed keys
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
		if (type_gap) ms(type_gap);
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
		} else if (a == "-savefloppy") {  // writes the image of floppy 0 as it is now
			FILE *f = fopen(argv[++i], "wb"); if (!f) { perror(argv[i]); return 2; }
			fwrite(disk[0].data(), 1, disk[0].size(), f); fclose(f);
		} else if (a == "-sdfloppy") {  // after -floppy: the image goes through rtl/floppy_sd.sv; N clocks before a block comes
			fs_delay = atoi(argv[++i]); top->fsd_en = 1;
			top->fsd_size = 256256; top->fsd_mounted = 1; run(3); top->fsd_mounted = 0; run(3);
		} else if (a == "-mx16") {    // -mx16 prom winchester: MX-16 with the MEGA PROM and a disk image, then reset
			FILE *f = fopen(argv[++i], "rb"); if (!f) { perror(argv[i]); return 2; }
			int hi, lo, ad = 0;
			while (ad < 4096 && (hi = fgetc(f)) != EOF && (lo = fgetc(f)) != EOF) { top->prom_addr = ad++; top->prom_din = hi << 8 | lo; top->prom_we = 1; tick(); }
			top->prom_we = 0;
			for (ad = 0; ad < 256 && (hi = fgetc(f)) != EOF; ad++) { top->cprom_addr = ad; top->cprom_din = hi; top->cprom_we = 1; tick(); }
			top->cprom_we = 0; fclose(f);
			f = fopen(argv[++i], "rb"); if (!f) { perror(argv[i]); return 2; }
			hd.resize(615 * 4 * 16 * 512); fread(hd.data(), 1, hd.size(), f); fclose(f);
			top->hd_ready = 1; top->mx16 = 1; top->reset = 1; run(100); top->reset = 0; run(20000);
		} else if (a == "-rtc") {       // real-time clock present, set to MMDDhhmmss
			top->rtc_time = strtoull(argv[++i], 0, 16); top->clock_en = 1; top->rtc_set = !top->rtc_set; tick();
		} else if (a == "-dev") top->term_dev = atoi(argv[++i]);
		else if (a == "-speed") top->speed = atoi(argv[++i]);
		else if (a == "-colour") top->colour = atoi(argv[++i]);
		else if (a == "-boot") { top->boot = 1; tick(); top->boot = 0; }
		else if (a == "-ms") ms(atoi(argv[++i]));
		else if (a == "-gap") type_gap = atoi(argv[++i]);
		else if (a == "-echo") top->local_echo = 1;
		else if (a == "-wait") {      // -wait text: run until the terminal has printed the text (10 s at most), then 0.3 s more
			static size_t from; std::string t = argv[++i]; int n = 0;
			while (out_text.find(t, from) == std::string::npos && n++ < 10000) ms(1);
			if (n >= 10000) fprintf(stderr, "-wait %s: not printed\n", t.c_str());
			from = out_text.size(); ms(300);
		}
		else if (a == "-type") type(argv[++i]);
		else if (a == "-keys") {      // F-keys, hex digits and < > for the panel
			char *t = strtok(argv[++i], " ");
			for (; t; t = strtok(0, " ")) {
				if (fkeys.count(t)) key(fkeys.at(t));
				else if (!strcmp(t, "<")) key(0x6B, true); else if (!strcmp(t, ">")) key(0x74, true);
				else if (!strcmp(t, "PGUP")) key(0x7D, true); else if (!strcmp(t, "PGDN")) key(0x7A, true);
				else if (!strcmp(t, "WUP") || !strcmp(t, "WDN")) { top->wheel = t[1] == 'U' ? 0xff : 1; top->wheel_stb = 1; tick(); top->wheel_stb = 0; }
				else if (!strcmp(t, "ALT")) { top->ps2_key = (top->ps2_key ^ 0x400) & 0x400 | 0x200 | 0x11; ms(1); }     // held until "alt"
				else if (!strcmp(t, "alt")) { top->ps2_key = (top->ps2_key ^ 0x400) & 0x400 | 0x11; ms(1); }
				else if (strspn(t, "0123456789abcdef") == strlen(t)) {      // a hex word: all data keys down, then up those that are 1
					static const int sw[] = {0x15,0x1D,0x24,0x2D,0x2C,0x35,0x3C,0x43,0x1C,0x1B,0x23,0x2B,0x34,0x33,0x3B,0x42};
					unsigned v = strtoul(t, 0, 16); key(0x66);
					for (int b = 0; b < 16; b++) if (v & (0x8000 >> b)) key(sw[b]);
				}
				else type(t);
				ms(1);
			}
		} else if (a == "-shot") shot(argv[++i]);
		else if (a == "-dump") {    // -dump N: the first N words of memory, to stderr
			int n = atoi(argv[++i]);
			if (!n) { auto &r = top->rootp->sim_top__DOT__mera400__DOT__MEM__DOT__RAM__DOT__ram; int nz = 0, first = -1, last = -1;
				for (int k = 0; k < 196608; k++) { if (r[k]) { nz++; if (first < 0) first = k; last = k; } if (k < 196607 && r[k] == 0xf000 && r[k + 1] == 0x0100) fprintf(stderr, "f000 0100 at %05x\n", k); }
				fprintf(stderr, "nonzero words %d, first %05x, last %05x\n", nz, first, last); }
			for (int k = 0; k < n; k++) fprintf(stderr, "%04x%c", top->rootp->sim_top__DOT__mera400__DOT__MEM__DOT__RAM__DOT__ram[k], k % 16 == 15 ? '\n' : ' ');
			fprintf(stderr, "\n");
		}
		else if (a == "-text") { fwrite(out_text.data(), 1, out_text.size(), stdout); fflush(stdout); }
	}
	fprintf(stderr, "cycles %llu, indicators %03x, leds %04x\n", cycles, top->indicators, top->leds);
	return 0;
}
