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
static int tx_wait;
static std::string term_in; static size_t in_pos; static int in_gap = 20000;
static int char_ticks = 100;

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

static void tick()
{
	floppy_before();
	top->term_tx_done = 0; top->term_rx_stb = 0;
	if (tx_wait && !--tx_wait) top->term_tx_done = 1;
	if (in_pos < term_in.size() && !--in_gap) { top->term_rx_data = term_in[in_pos++]; top->term_rx_stb = 1; in_gap = 3000; }
	top->clk = 1; top->eval();
	if (top->term_tx_stb) { if (term_out) { fputc(top->term_tx_data, term_out); fflush(term_out); } tx_wait = char_ticks; }
	floppy_after();
	top->clk = 0; top->eval();
	cycles++;
}
static void run(int n) { while (n--) tick(); }
static void fn(int key, int v) { top->fn = key; top->fn_v = v; top->fn_trig = 1; tick(); top->fn_trig = 0; run(50); }

#define R top->rootp
static unsigned ir() { return R->mera400__DOT__CPU0__DOT__PD__DOT__REG_IR__DOT__q; }

int main(int argc, char **argv)
{
	if (argc < 2) return 2;
	int delay = 0; bool clock = false; long keys = -1, ic = -1; long long max = 400000000; const char *dump = 0; int resume = 0;
	for (int i = 2; i < argc; i++) {
		if (!strcmp(argv[i], "-clock")) clock = true;
		else if (!strcmp(argv[i], "-max")) max = atoll(argv[++i]);
		else if (!strcmp(argv[i], "-in")) term_in = argv[++i];
		else if (!strcmp(argv[i], "-out")) term_out = fopen(argv[++i], "wb");
		else if (!strcmp(argv[i], "-dump")) dump = argv[++i];
		else if (!strcmp(argv[i], "-resume")) resume = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-floppy")) floppy_make(argv[++i]);
		else if (!strcmp(argv[i], "-delay")) delay = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-chartime")) char_ticks = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-keys")) keys = strtol(argv[++i], 0, 0);
		else if (!strcmp(argv[i], "-ic")) ic = strtol(argv[++i], 0, 0);
	}
	top = new Vmera400;
	top->mem_delay = delay; top->term_dev = 0; top->flop_dev = 2;
	run(100);
	fn(2, 0);            // CLOCK off
	fn(11, 1);           // CLEAR
	run(600);

	FILE *f = fopen(argv[1], "rb");
	if (!f) { perror(argv[1]); return 2; }
	int hi, lo, a = 0;
	while ((hi = fgetc(f)) != EOF && (lo = fgetc(f)) != EOF) {
		top->ext_addr = a++; top->ext_din = hi << 8 | lo; top->ext_we = 1; tick();
	}
	top->ext_we = 0; fclose(f);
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
		FILE *d = fopen(dump, "wb");
		for (int i = 0; i < 16; i++) fputc(R->mera400__DOT__MEM__DOT__ral[i], d);
		for (int i = 0; i < 65536; i++) { unsigned w = R->mera400__DOT__MEM__DOT__RAM__DOT__ram[i]; fputc(w >> 8, d); fputc(w & 255, d); }
		fclose(d);
	}
	return 0;
}
