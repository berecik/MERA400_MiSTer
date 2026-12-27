// Runs one MERA-400 program on the simulated machine, the way the em400 test runner does:
// CLEAR, load at address 0, START, wait for HLT. Prints the final state as "name value" lines.
// usage: test_cpu program.bin [-clock] [-max N] [-in text] [-out file] [-dump file]
#include "Vmera400.h"
#include "Vmera400___024root.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

static Vmera400 *top;
static unsigned long long cycles;
static FILE *term_out;
static std::string seen_text;
static int tx_wait;
static std::string term_in; static size_t in_pos; static int in_gap = 20000;
static int char_ticks = 100, in_gap0 = 3000; static bool nohlt, trace;
// -type: text typed like a person would: each character after the terminal has been quiet for a while
static FILE *iolog;
static std::string typed; static size_t typed_pos; static long long last_out = -1, last_in; static int quiet_gap = 5000000, quiet_long = 5000000;   // -quiet N, -quietlong N: silence before a typed character, and before the first one of a line

// floppy storage: 4 drives of 77 tracks x 26 sectors x 128 bytes
static std::vector<unsigned char> disk[4];
static unsigned char fbuf[128];
static int f_wait, f_op, f_drive, f_lsn;
static void floppy_before()
{
	top->s_done = 0;
	if (f_wait && !--f_wait) {
		top->s_done = 1; top->s_err = 0;
		if (disk[f_drive].empty()) top->s_err = f_op == 3 ? 0 : 1;
		else if (f_op == 1) memcpy(fbuf, &disk[f_drive][f_lsn * 128], 128);
		else if (f_op == 2) memcpy(&disk[f_drive][f_lsn * 128], fbuf, 128);
	}
}
static void floppy_after()
{
	if (top->b_we) fbuf[top->b_addr] = top->b_wdata;
	top->b_rdata = fbuf[top->b_addr];
	if (top->s_rd | top->s_wr | top->s_prep) {
		f_op = top->s_rd ? 1 : top->s_wr ? 2 : 3; f_drive = top->s_drive; f_lsn = top->s_lsn; f_wait = 300;
	}
}
static void floppy_make(const char *kind)
{
	for (int d = 0; d < 4; d++) {
		disk[d].assign(77 * 26 * 128, 0);
		if (!strcmp(kind, "prewrite"))
			for (int s = 0; s < 77 * 26; s++) {
				int n = d * 77 * 26 + s; unsigned char *p = &disk[d][s * 128];
				p[0] = n >> 8; p[1] = n; for (int i = 2; i < 128; i++) p[i] = i;
			}
		else if (strcmp(kind, "empty")) {
			if (d) { disk[d].clear(); continue; }
			FILE *f = fopen(kind, "rb"); if (!f) { perror(kind); exit(2); }
			fread(disk[0].data(), 1, disk[0].size(), f); fclose(f);
		}
	}
}

// Winchester disk of MULTIX: 615 cylinders x 4 heads x 16 sectors x 512 bytes, served the way
// the MiSTer HPS serves an SD card image
static std::vector<unsigned char> hd; static const char *hd_file; static bool hd_dirty;
static int hd_state, hd_pos, hd_wait; static unsigned hd_lba; static bool hd_write;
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
		if (o < hd.size()) { hd[o] = top->hd_buff_din; hd_dirty = true; }
		hd_pos++; hd_state = 2; hd_wait = 1;
		break; }
	}
}

static void tick()
{
	hd_tick();
	floppy_before();
	top->term_tx_done = 0; top->term_rx_stb = 0;
	if (tx_wait && !--tx_wait) top->term_tx_done = 1;
	if (in_pos < term_in.size() && !--in_gap) { top->term_rx_data = term_in[in_pos++]; top->term_rx_stb = 1; in_gap = in_gap0; }
	if (typed_pos < typed.size() && last_out >= 0 && (long long)cycles - last_out > (typed_pos && typed[typed_pos - 1] != '\r' ? quiet_gap : quiet_long) && (long long)cycles - last_in > quiet_gap) {
		top->term_rx_data = typed[typed_pos++]; top->term_rx_stb = 1; last_in = cycles;
		if (iolog) { fprintf(iolog, "%llu key %02x\n", cycles, top->term_rx_data); fflush(iolog); }
	}
	top->clk = 1; top->eval();
	if (top->term_tx_stb) { last_out = cycles; seen_text += (char)top->term_tx_data; if (iolog) fprintf(iolog, "%llu out %02x %c\n", cycles, top->term_tx_data, top->term_tx_data >= 32 && top->term_tx_data < 127 ? top->term_tx_data : '.'); if (term_out) { fputc(top->term_tx_data, term_out); fflush(term_out); } tx_wait = char_ticks; }
	floppy_after();
	top->clk = 0; top->eval();
	cycles++;
}
static void run(int n) { while (n--) tick(); }
static void fn(int key, int v) { top->fn = key; top->fn_v = v; top->fn_trig = 1; tick(); top->fn_trig = 0; run(50); }

#define R top->rootp
static unsigned ir() { return R->mera400__DOT__CPU0__DOT__PD__DOT__REG_IR__DOT__q; }

static int flopdev = 2;
// -traceafter text [-tracelines N]: the trace starts when the terminal has printed the text and ends after N instructions
static int trace_key;   // -tracekey N: the trace starts when N characters have been typed
static const char *trace_after; static long trace_lines = 200000, trace_left; static bool trace_done;
int main(int argc, char **argv)
{
	if (argc < 2) return 2;
	int delay = 0, elwro = 1; bool mega = false, mod = false, multix = false, mxslow = false; int hdline = 28, termdev = 0; const char *prom = 0, *rtc = 0; bool clock = false; long keys = -1, ic = -1; long long max = 400000000; const char *dump = 0; int resume = 0;
	for (int i = 2; i < argc; i++) {
		if (!strcmp(argv[i], "-clock")) clock = true;
		else if (!strcmp(argv[i], "-max")) max = atoll(argv[++i]);
		else if (!strcmp(argv[i], "-in")) term_in = argv[++i];
		else if (!strcmp(argv[i], "-out")) term_out = fopen(argv[++i], "wb");
		else if (!strcmp(argv[i], "-dump")) dump = argv[++i];
		else if (!strcmp(argv[i], "-resume")) resume = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-floppy")) floppy_make(argv[++i]);
		else if (!strcmp(argv[i], "-flopdev")) flopdev = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-elwro")) elwro = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-mega")) mega = true;
		else if (!strcmp(argv[i], "-mod")) mod = true;
		else if (!strcmp(argv[i], "-prom")) prom = argv[++i];
		else if (!strcmp(argv[i], "-rtc")) rtc = argv[++i];        // real-time clock present, set to MMDDhhmmss
		else if (!strcmp(argv[i], "-multix")) multix = true;
		else if (!strcmp(argv[i], "-mxslow")) mxslow = true;
		else if (!strcmp(argv[i], "-termdev")) termdev = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-ingap")) in_gap = in_gap0 = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-nohlt")) nohlt = true;
		else if (!strcmp(argv[i], "-type")) typed = argv[++i];
		else if (!strcmp(argv[i], "-iolog")) iolog = fopen(argv[++i], "w");
		else if (!strcmp(argv[i], "-quiet")) quiet_gap = quiet_long = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-quietlong")) quiet_long = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-trace")) trace = true;
		else if (!strcmp(argv[i], "-traceafter")) trace_after = argv[++i];
		else if (!strcmp(argv[i], "-tracekey")) trace_key = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-tracelines")) trace_lines = atol(argv[++i]);
		else if (!strcmp(argv[i], "-hdline")) hdline = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-winch")) {     // disk image; "-winch new" makes an empty one
			hd_file = argv[++i];
			hd.assign(615 * 4 * 16 * 512, 0);
			if (!strcmp(hd_file, "fill")) {      // every sector from cylinder 1 on holds its number, then bytes 2, 3, ...
				for (int n = 0; n < 614 * 64; n++) {
					unsigned char *p = &hd[(64 + n) * 512];
					p[0] = n >> 8; p[1] = n; for (int i = 2; i < 512; i++) p[i] = i;
				}
				hd_file = 0;
			} else if (strcmp(hd_file, "new")) {
				FILE *hf = fopen(hd_file, "rb"); if (!hf) { perror(hd_file); return 2; }
				if (fread(hd.data(), 1, hd.size(), hf) != hd.size()) { fprintf(stderr, "%s: wrong size\n", hd_file); return 2; }
				fclose(hf);
			} else hd_file = 0;
		}
		else if (!strcmp(argv[i], "-delay")) delay = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-chartime")) char_ticks = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-keys")) keys = strtol(argv[++i], 0, 0);
		else if (!strcmp(argv[i], "-ic")) ic = strtol(argv[++i], 0, 0);
	}
	top = new Vmera400;
	top->mem_delay = delay; top->term_dev = termdev; top->flop_dev = flopdev;
	top->elwro_cnt = elwro; top->mega_en = mega; top->cpu_mod = mod;
	top->multix_en = multix; top->multix_fast = !mxslow; top->hd_ready = !hd.empty(); top->hd_line = hdline;
	if (prom) {
		FILE *pf = fopen(prom, "rb"); if (!pf) { perror(prom); return 2; }
		int h, l, pa = 0;
		while (pa < 4096 && (h = fgetc(pf)) != EOF && (l = fgetc(pf)) != EOF) {
			top->prom_addr = pa++; top->prom_din = h << 8 | l; top->prom_we = 1; tick();
		}
		top->prom_we = 0;
		for (pa = 0; pa < 256 && (h = fgetc(pf)) != EOF; pa++) {       // the PROM of the real-time clock follows
			top->cprom_addr = pa; top->cprom_din = h; top->cprom_we = 1; tick();
		}
		top->cprom_we = 0; fclose(pf);
	}
	if (rtc) {
		unsigned long long t = strtoull(rtc, 0, 16);
		top->clock_en = 1; top->rtc[0] = t; top->rtc[1] = t >> 32; top->rtc[2] = 1; tick();
	}
	run(100);
	fn(2, 0);            // CLOCK off
	fn(11, 1);           // CLEAR
	run(600);

	if (strcmp(argv[1], "-")) {      // "-": no program, e.g. to start from the MEGA PROM with -ic 0xf000
		FILE *f = fopen(argv[1], "rb");
		if (!f) { perror(argv[1]); return 2; }
		int hi, lo, a = 0;
		while ((hi = fgetc(f)) != EOF && (lo = fgetc(f)) != EOF) {
			top->ext_addr = a++; top->ext_din = hi << 8 | lo; top->ext_we = 1; tick();
		}
		top->ext_we = 0; fclose(f);
	}
	run(10);
	if (ic >= 0) {       // register selector on IC, value on the keys, LOAD
		top->rotary = 8; top->rotary_trig = 1; top->keys = ic; top->keys_trig = 1; tick(); top->rotary_trig = 0; top->keys_trig = 0; run(20);
		fn(8, 1); run(200);
	}
	if (keys >= 0) { top->keys = keys; top->keys_trig = 1; tick(); top->keys_trig = 0; run(20); }
	if (clock) fn(2, 1);
	fn(0, 1);            // START

	const char *result = "timeout"; char buf[32];
	int quiet = 0;
	while ((long long)cycles < max) {
		tick();
		int wait = top->indicators & 2, runl = top->indicators & 4;   // indicators[0:9]: bit 8 = WAIT, 7 = RUN
		if (trace_after && !trace && !trace_done && seen_text.find(trace_after) != std::string::npos) { trace = true; trace_left = trace_lines; }
		if (trace_key && !trace && !trace_done && (int)typed_pos >= trace_key) { trace = true; trace_after = ""; trace_left = trace_lines; }
		if (trace && trace_after && trace_left <= 0) { trace = false; trace_done = true; }
		if (trace_done) break;
		if (trace) {             // one line for every instruction fetched
			static unsigned last_ir = ~0u, last_ic = ~0u;
			unsigned i = ir(), c = R->mera400__DOT__CPU0__DOT__PA__DOT__REG_IC__DOT__ic;
			if (i != last_ir || c != last_ic) { trace_left--; fprintf(stderr, "%llu ic=%04x ir=%04x r1=%04x q=%d\n", cycles, c, i, (unsigned)R->mera400__DOT__CPU0__DOT__PR__DOT__USER_REGS__DOT__mem[1], (int)R->mera400__DOT__CPU0__DOT__q); last_ir = i; last_ic = c; }
		}
		if (trace) {             // and one for every memory cycle
			static int was;
			int now = (R->mera400__DOT__b_r || R->mera400__DOT__b_w) && R->mera400__DOT__m_ok;
			if (now && !was) fprintf(stderr, "    %s %x:%04x = %04x\n", R->mera400__DOT__b_r ? "rd" : "wr", (unsigned)R->mera400__DOT__b_nb, (unsigned)R->mera400__DOT__b_ad, (unsigned)R->mera400__DOT__b_dt);
			was = now;
		}
		if (iolog) {             // every I/O instruction: IN/OU, address, data, answer
			static int was;
			int s = R->mera400__DOT__b_s, f = R->mera400__DOT__b_f, ok = R->mera400__DOT__b_ok, en = R->mera400__DOT__b_en;
			int now = (s || f) && (ok || en);
			if (now && !was && !(R->mera400__DOT__b_ad & 1))
				fprintf(iolog, "%llu %s %04x %04x %s\n", cycles, f ? "in" : "ou", (unsigned)R->mera400__DOT__b_ad, (unsigned)R->mera400__DOT__b_dt, ok ? "ok" : "en");
			was = now;
		}
		if (nohlt) continue;       // run for -max cycles whatever the CPU does (an operating system idles in HLT)
		if (!runl && !wait) {
			if (++quiet > 2000) {
				if (resume) { resume--; quiet = 0; fn(0, 0); fn(0, 1); continue; }
				result = "stop"; break;
			}
		} else if (wait && (ir() & 0xfdc0) == 0xec00 && (ir() & 0x3f) >= 040) {
			if (++quiet > 20000) { snprintf(buf, sizeof buf, "hlt %03o", ir() & 0x3f); result = buf; break; }
		} else quiet = 0;
	}
	int alarm = top->indicators & 1;
	fn(0, 0);            // STOP
	run(200);

	printf("finish %s\n", result);
	printf("cycles %llu\n", cycles);
	printf("alarm %d\n", alarm);
	printf("r0 %u\n", (unsigned)R->mera400__DOT__CPU0__DOT__PR__DOT__REG_R0__DOT__r0);
	for (int i = 1; i < 8; i++) printf("r%d %u\n", i, (unsigned)R->mera400__DOT__CPU0__DOT__PR__DOT__USER_REGS__DOT__mem[i]);
	printf("ic %u\n", (unsigned)R->mera400__DOT__CPU0__DOT__PA__DOT__REG_IC__DOT__ic);
	printf("ir %u\n", ir());
	printf("rm %u\n", (unsigned)R->mera400__DOT__CPU0__DOT__PP__DOT__RM__DOT__rs);
	printf("q %u\n", (unsigned)R->mera400__DOT__CPU0__DOT__q);
	printf("bs %u\n", (unsigned)R->mera400__DOT__CPU0__DOT__PR__DOT__bs);
	printf("nb %u\n", (unsigned)R->mera400__DOT__CPU0__DOT__PR__DOT__nb);
	printf("rz %u\n", (unsigned)R->mera400__DOT__CPU0__DOT__PP__DOT_____05Frz);
	printf("mc %u\n", (unsigned)R->mera400__DOT__CPU0__DOT__PM__DOT__MC__DOT__mc);
	if (dump) {
		// every logical page (block << 4 | page): 1 byte "present", then its 4096 words if present
		FILE *d = fopen(dump, "wb");
		const int es = (ELWRO_MODULES + 1) / 2, first = 16 - MEGA_MODULES;
		for (int pg = 0; pg < 256; pg++) {
			long base = -1; int kind = 0;           // 1 RAM, 2 PROM, 3 ones
			for (int fr = 0; fr < 8 * ELWRO_MODULES && !kind; fr++)
				if (R->mera400__DOT__MEM__DOT__ral[fr] == pg) { kind = 1; base = (long)fr << 12; }
			if (!kind && mega) {
				unsigned e = R->mera400__DOT__MEM__DOT__mmap[pg];
				if (pg == 0x0f && !R->mera400__DOT__MEM__DOT__prom_hidden) kind = 2;
				else if (R->mera400__DOT__MEM__DOT__alloc_done && (e & 0x100)) {
					int m = e >> 4 & 15;
					if (m >= first) { kind = 1; base = ((long)(es + m - first) << 16) | (e & 15) << 12; } else kind = 3;
				}
			}
			fputc(kind ? 1 : 0, d);
			if (kind) for (int i = 0; i < 4096; i++) {
				unsigned w = kind == 1 ? R->mera400__DOT__MEM__DOT__RAM__DOT__ram[base + i] : kind == 2 ? R->mera400__DOT__MEM__DOT__prom[i] : 0xffff;
				fputc(w >> 8, d); fputc(w & 255, d);
			}
		}
		fclose(d);
	}
	return 0;
}
