// MERA-400 for MiSTer: program of the MULTIX peripheral processor (see rtl/multix.sv).
// It does what the MULTIX of the em400 emulator does (em400/src/io/mx, by Jakub Filipowicz):
// set configuration, attach, detach, status, transmit; Winchester disk on physical line 28.
// License: GPL-2.0 or later.
typedef unsigned char  u8;
typedef unsigned short u16;
typedef unsigned int   u32;

#define REG(n)      (*(volatile u32 *)(0x10000 + 4 * (n)))
#define STATUS      REG(0)
#define CMD         REG(1)
#define CTRL        REG(2)
#define INTSPEC     REG(3)
#define MEM_ADDR    REG(4)
#define MEM_DATA    REG(5)
#define HD_LBA      REG(8)
#define HD_CMD      REG(9)
#define TIMER       REG(10)
#define HDBUF       ((volatile u32 *)0x11000)   // sector buffer, one byte in a word

#define ST_CMD      0x01
#define ST_PUSH     0x02
#define ST_HD_READY 0x04
#define ST_MEM_ERR  0x20
#define ST_INTSPEC  0x40
#define ST_FAST     0x80

#define LINES 32

enum { CMD_ERR_0, CMD_TEST, CMD_ATTACH, CMD_STATUS, CMD_TRANSMIT, CMD_SETCFG, CMD_ERR_6, CMD_ERR_7,
       CMD_ERR_8, CMD_REQUEUE, CMD_DETACH, CMD_ABORT, CMD_ERR_C, CMD_ERR_D, CMD_ERR_E, CMD_ERR_F };

enum { IRQ_INIEA, IRQ_INSKA, IRQ_IWYZE, IRQ_IWYTE, IRQ_INKON, IRQ_IUKON, IRQ_INKOT, IRQ_ISTRE, IRQ_INSTR,
       IRQ_INKST, IRQ_IDOLI, IRQ_INDOL, IRQ_INKDO, IRQ_IETRA, IRQ_INTRA, IRQ_INKTR, IRQ_ITRER,
       IRQ_ITRAB = 19, IRQ_IABTR, IRQ_INABT, IRQ_INKAB, IRQ_IODLI, IRQ_INODL, IRQ_INKOD,
       IRQ_INPAO = 32, IRQ_IPARE, IRQ_IOPRU, IRQ_IEPS0, IRQ_IEPS6, IRQ_IEPS7, IRQ_IEPS8,
       IRQ_IEPSC, IRQ_IEPSD, IRQ_IEPSE, IRQ_IEPSF };

enum { DIR_NONE = 0, DIR_INPUT = 2, DIR_OUTPUT = 4, DIR_HALF_DUPLEX = 6, DIR_FULL_DUPLEX = 7 };
enum { PHY_USART_ASYNC, PHY_8255, PHY_USART_SYNC, PHY_WINCHESTER, PHY_MTAPE, PHY_FLOPPY, PHY_CNT };
enum { PROTO_PUNCH_READER, PROTO_PUNCHER, PROTO_TERMINAL, PROTO_SOM_PUNCH_READER, PROTO_SOM_PUNCHER,
       PROTO_SOM_TERMINAL, PROTO_WINCHESTER, PROTO_MTAPE, PROTO_FLOPPY, PROTO_CNT };
enum { SC_E_CONFSET, SC_E_NUMLINES, SC_E_DEVTYPE, SC_E_DIR, SC_E_PHY_INCOMPLETE, SC_E_PROTO_MISSING,
       SC_E_PHY_UNUSED, SC_E_DIR_MISMATCH, SC_E_PHY_USED, SC_E_NOMEM, SC_E_PROTO_MISMATCH,
       SC_E_PROTO_PARAMS, SC_E_CNT, SC_E_OK };

#define LSTATE_ATTACHED (1u << 8)
#define LSTATE_TRANS    (1u << 9)
#define LSTATE_ATTACH   (1u << 16)
#define LSTATE_DETACH   (1u << 17)
#define LSTATE_ABORT    (1u << 18)
#define LSTATE_STATUS   (1u << 19)

// Winchester
enum { WINCH_OP_FORMAT_SPARE, WINCH_OP_FORMAT_TRACK, WINCH_OP_READ, WINCH_OP_WRITE, WINCH_OP_PARK = 5 };
#define WS_NOT_READY (1u << 14)
#define WS_ERR       (1u << 8)
#define WS_NO_SECTOR (1u << 4)
#define WINCH_CYLS  615
#define WINCH_HEADS 4
#define WINCH_SPT   16
#define WINCH_LINE  ((STATUS >> 8) & 31)   // the physical line with the disk drive (28 in the MX-16)

struct line {
	u8  used, dir, type;
	signed char proto;            // -1: no protocol
	signed char log_n;
	u8  heads;                    // Winchester: heads in the logical addressing
	u32 status;
};

static struct line plines[LINES];
static signed char llines[LINES];     // logical line -> physical line, -1: none
static int configured;

// ---- small library (no multiply or divide in the processor) -----------------------------
static u32 udiv(u32 a, u32 b, u32 *rem)
{
	u32 q = 0, r = 0;
	for (int i = 31; i >= 0; i--) {
		r = (r << 1) | ((a >> i) & 1);
		if (r >= b) { r -= b; q |= 1u << i; }
	}
	if (rem) *rem = r;
	return q;
}

static void delay_us(u32 us)
{
	u32 t0 = TIMER;
	while (TIMER - t0 < us) ;
}

// ---- memory of the MERA-400 --------------------------------------------------------------
static int mem_read(u32 nb, u32 addr, u16 *data, int len)
{
	MEM_ADDR = (nb << 16) | (addr & 0xffff);
	for (int i = 0; i < len; i++) data[i] = MEM_DATA;
	return !(STATUS & ST_MEM_ERR);
}

static int mem_write(u32 nb, u32 addr, const u16 *data, int len)
{
	MEM_ADDR = (nb << 16) | (addr & 0xffff);
	for (int i = 0; i < len; i++) MEM_DATA = data[i];
	return !(STATUS & ST_MEM_ERR);
}

// ---- interrupts ----------------------------------------------------------------------------
#define INTQ 64
static u16 intq[INTQ];
static u32 intq_head, intq_cnt;

static void int_push(void)
{
	if (intq_cnt && !(STATUS & ST_INTSPEC)) {
		INTSPEC = intq[intq_head];
		intq_head = (intq_head + 1) & (INTQ - 1);
		intq_cnt--;
	}
}

static void int_enqueue(u32 intr, u32 line)
{
	if (intq_cnt < INTQ) {
		intq[(intq_head + intq_cnt) & (INTQ - 1)] = (intr << 8) | line;
		intq_cnt++;
	}
	int_push();
}

static void cmd_requeue(void)
{
	u32 spec = INTSPEC;               // takes the specification away from the CPU
	if (spec != IRQ_INIEA && intq_cnt < INTQ) {
		intq_head = (intq_head - 1) & (INTQ - 1);
		intq[intq_head] = spec;
		intq_cnt++;
	}
	int_push();
}

// ---- lines -----------------------------------------------------------------------------------
static void lines_deinit(void)
{
	for (int i = 0; i < LINES; i++) {
		llines[i] = -1;
		plines[i].used = plines[i].dir = plines[i].type = 0;
		plines[i].proto = -1;
		plines[i].log_n = -1;
		plines[i].status = 0;
	}
}

static int line_conf_phy(int phy_n, u32 data)
{
	u32 dir  = (data >> 13) & 7;
	u32 used = (data >> 12) & 1;
	u32 type = (data >> 8) & 15;

	if (type >= PHY_CNT) return SC_E_DEVTYPE;
	if (type == PHY_USART_SYNC || type == PHY_USART_ASYNC) {
		if (dir != DIR_OUTPUT && dir != DIR_INPUT && dir != DIR_HALF_DUPLEX && dir != DIR_FULL_DUPLEX) {
			if (used) return SC_E_DIR;
			else if (dir != DIR_NONE) return SC_E_DIR;
		}
	} else if (type == PHY_8255) {
		if (dir != DIR_OUTPUT && dir != DIR_INPUT) return SC_E_DIR;
	} else {
		if (dir != DIR_NONE) return SC_E_DIR;
	}
	plines[phy_n].dir = dir;
	plines[phy_n].used = used;
	plines[phy_n].type = type;
	return SC_E_OK;
}

// protocol: direction it needs and the two line types it can work on (-1: none)
static const signed char proto_dir[PROTO_CNT]  = { DIR_INPUT, DIR_OUTPUT, DIR_INPUT | DIR_OUTPUT, -1, -1, -1, DIR_NONE, DIR_NONE, DIR_NONE };
static const signed char proto_phy0[PROTO_CNT] = { PHY_USART_ASYNC, PHY_USART_ASYNC, PHY_USART_ASYNC, -1, -1, -1, PHY_WINCHESTER, PHY_MTAPE, PHY_FLOPPY };
static const signed char proto_phy1[PROTO_CNT] = { PHY_8255, PHY_8255, PHY_8255, -1, -1, -1, -1, -1, -1 };

static int line_conf_log(int phy_n, int log_n, const u16 *data)
{
	u32 proto = data[0] >> 8;
	struct line *pl = &plines[phy_n];

	if (!pl->used) return SC_E_PHY_UNUSED;
	for (int i = 0; i < LINES; i++) if (llines[i] == phy_n) return SC_E_PHY_USED;
	if (proto >= PROTO_CNT || proto_dir[proto] < 0) return SC_E_PROTO_MISSING;
	if ((proto_dir[proto] & pl->dir) != proto_dir[proto]) return SC_E_DIR_MISMATCH;
	if (pl->type != proto_phy0[proto] && (proto_phy1[proto] < 0 || pl->type != proto_phy1[proto])) return SC_E_PROTO_MISMATCH;

	if (proto == PROTO_WINCHESTER) pl->heads = ((data[1] >> 8) & 7) + 1;
	else if (proto == PROTO_FLOPPY) { if ((data[1] >> 8) >= 3) return SC_E_PROTO_PARAMS; }

	pl->log_n = log_n;
	pl->proto = proto;
	pl->status = 0;
	llines[log_n] = phy_n;
	return SC_E_OK;
}

static u16 cfg[LINES + 4 * LINES];

static void cmd_setcfg(u32 addr)
{
	u32 ret_int = IRQ_INKON, ret_err = 0;
	u32 phy_desc_count, log_count, cur_line = 0;
	int res;
#define CFGERR(err, line) do { ret_int = IRQ_INKON; ret_err = ((err) << 8) | (line); goto fail; } while (0)

	if (configured) CFGERR(SC_E_CONFSET, 0);

	if (!mem_read(0, addr, cfg, 1)) { ret_int = IRQ_INKOT; goto fail; }
	phy_desc_count = cfg[0] >> 8;
	log_count      = cfg[0] & 255;

	// the descriptions are read before the counts are checked, as in em400
	{
		u32 size = phy_desc_count + 4 * log_count;
		u16 w;
		MEM_ADDR = (addr + 2) & 0xffff;
		for (u32 i = 0; i < size; i++) {
			w = MEM_DATA;
			if (i < sizeof cfg / sizeof cfg[0]) cfg[i] = w;
		}
		if (STATUS & ST_MEM_ERR) { ret_int = IRQ_INKOT; goto fail; }
	}

	if (phy_desc_count == 0 || phy_desc_count > LINES || log_count == 0 || log_count > LINES) CFGERR(SC_E_NUMLINES, 0);

	for (u32 i = 0; i < phy_desc_count; i++) {
		u32 count = (cfg[i] & 31) + 1;
		for (u32 j = 0; j < count; j++, cur_line++) {
			if (cur_line >= LINES) CFGERR(SC_E_NUMLINES, 0);
			res = line_conf_phy(cur_line, cfg[i]);
			if (res != SC_E_OK) CFGERR(res, cur_line);
		}
	}

	// lines come in groups of four of the same kind; only one tape formatter
	{
		int tape_formatters = 0;
		for (u32 i = 0; i < LINES; i += 4) {
			if (plines[i].type == PHY_MTAPE && ++tape_formatters > 1) CFGERR(SC_E_PHY_INCOMPLETE, i);
			for (u32 j = 1; j <= 3; j++)
				if (plines[i + j].type != plines[i].type) CFGERR(SC_E_PHY_INCOMPLETE, i + j);
		}
	}

	for (u32 i = 0; i < log_count; i++) {
		const u16 *log_data = cfg + phy_desc_count + i * 4;
		res = line_conf_log(log_data[0] & 31, i, log_data);
		if (res != SC_E_OK) CFGERR(res, i);
	}

	ret_int = IRQ_IUKON;
	if (STATUS & ST_FAST) delay_us(5000);
	else {
		u32 floppies = 0;
		for (int i = 0; i < LINES; i++) if (plines[i].type == PHY_FLOPPY) floppies++;
		delay_us(1000 + cur_line * 350 + log_count * 700 + ((floppies + 3) >> 2) * 20000);
	}
	configured = 1;

fail:
	if (ret_int == IRQ_INKON) {
		u16 e = ret_err;
		if (ret_err != SC_E_CONFSET) lines_deinit();
		if (!mem_write(0, addr + 1, &e, 1)) ret_int = IRQ_INKOT;
	}
	int_enqueue(ret_int, 0);
}

// ---- Winchester ---------------------------------------------------------------------------------
struct chs { u32 c, h, s; };

static void lba2chs(u32 lba, struct chs *chs, u32 heads)
{
	u32 track = lba >> 4;                 // 16 sectors on a track
	chs->s = lba & 15;
	chs->c = udiv(track, heads, &chs->h);
	chs->c++;                             // the first cylinder is kept by MULTIX for relocated sectors
}

static void chs_next(struct chs *chs, u32 heads)
{
	if (++chs->s >= WINCH_SPT) {
		chs->s = 0;
		if (++chs->h >= heads) { chs->h = 0; chs->c++; }
	}
}

// reads (cmd 1) or writes (cmd 2) the sector buffer
static int winch_sector(u32 cmd, const struct chs *chs)
{
	if (chs->c >= WINCH_CYLS || chs->h >= WINCH_HEADS || chs->s >= WINCH_SPT) return 0;
	if (!(STATUS & ST_HD_READY)) return 0;
	HD_LBA = chs->s + (chs->h << 4) + (chs->c << 6);
	HD_CMD = cmd;
	return 1;
}

static u32 winch_transmit(struct line *pl, const u16 *data, u16 *ret)
{
	u32 op = (data[0] >> 8) & 7;
	u32 nb = data[0] & 15, addr = data[1], len = (u32)data[2] + 1;
	u32 sector = ((u32)(data[3] & 255) << 16) + data[4];
	u32 done = 0;
	struct chs chs;

	ret[0] = 0; ret[1] = 0;
	if (!(STATUS & ST_HD_READY)) { ret[1] = WS_NOT_READY; return IRQ_ITRER; }

	switch (op) {
	case WINCH_OP_FORMAT_SPARE:
	case WINCH_OP_PARK:
		return IRQ_IETRA;
	case WINCH_OP_FORMAT_TRACK:
		lba2chs(((u32)data[2] << 16) + data[3], &chs, pl->heads);
		for (int i = 0; i < 512; i++) HDBUF[i] = 0;
		for (int i = 0; i < 16; i++) {
			if (!winch_sector(2, &chs)) { ret[1] = WS_ERR | WS_NO_SECTOR; return IRQ_ITRER; }
			chs_next(&chs, pl->heads);
		}
		return IRQ_IETRA;
	case WINCH_OP_READ:
		lba2chs(sector, &chs, pl->heads);
		while (done < len) {
			u32 n = len - done;
			if (n > 256) n = 256;
			if (!winch_sector(1, &chs)) { ret[0] = done; ret[1] = WS_ERR | WS_NO_SECTOR; return IRQ_ITRER; }
			MEM_ADDR = (nb << 16) | ((addr + done) & 0xffff);
			for (u32 i = 0; i < n; i++) MEM_DATA = (HDBUF[2 * i] << 8) | HDBUF[2 * i + 1];
			if (STATUS & ST_MEM_ERR) return IRQ_INPAO;
			chs_next(&chs, pl->heads);
			done += n;
			ret[0] = done;
		}
		return IRQ_IETRA;
	case WINCH_OP_WRITE:
		lba2chs(sector, &chs, pl->heads);
		while (done < len) {
			u32 n = len - done;
			if (n > 256) n = 256;
			MEM_ADDR = (nb << 16) | ((addr + done) & 0xffff);
			for (u32 i = 0; i < n; i++) {
				u32 w = MEM_DATA;
				HDBUF[2 * i] = w >> 8; HDBUF[2 * i + 1] = w;
			}
			if (STATUS & ST_MEM_ERR) return IRQ_INPAO;
			if (!winch_sector(2, &chs)) { ret[0] = done; ret[1] = WS_ERR | WS_NO_SECTOR; return IRQ_ITRER; }
			chs_next(&chs, pl->heads);
			done += n;
			ret[0] = done;
		}
		return IRQ_IETRA;
	default:
		return IRQ_INTRA;
	}
}

// ---- line commands --------------------------------------------------------------------------------
struct route { u8 irq_reject, irq_no_line; u32 fail_pos, fail_neg, cmd_state; };

static const struct route *route(u32 cmd)
{
	static const struct route attach   = { IRQ_INDOL, IRQ_INKDO, LSTATE_ATTACH | LSTATE_ATTACHED, 0, LSTATE_ATTACH };
	static const struct route status   = { IRQ_INSTR, IRQ_INKST, LSTATE_STATUS, 0, LSTATE_STATUS };
	static const struct route transmit = { IRQ_INTRA, IRQ_INKTR, LSTATE_TRANS, LSTATE_ATTACHED, LSTATE_TRANS };
	static const struct route detach   = { IRQ_INODL, IRQ_INKOD, LSTATE_TRANS | LSTATE_DETACH, 0, LSTATE_DETACH };
	static const struct route abort    = { IRQ_INABT, IRQ_INKAB, 0, LSTATE_TRANS, LSTATE_ABORT };
	switch (cmd) {
	case CMD_ATTACH:   return &attach;
	case CMD_STATUS:   return &status;
	case CMD_TRANSMIT: return &transmit;
	case CMD_DETACH:   return &detach;
	default:           return &abort;
	}
}

static void cmd_line(u32 cmd, u32 log_n, u32 arg)
{
	const struct route *rt = route(cmd);
	struct line *pl;
	u16 data[16];
	u32 irq, in_len = 0, out_len = 0;
	int runnable = 1;

	if (log_n >= LINES || llines[log_n] < 0) { int_enqueue(rt->irq_no_line, log_n); return; }
	pl = &plines[(int)llines[log_n]];

	// what the protocol of the line can do, and the size of the command fields
	switch (cmd) {
	case CMD_ATTACH:
		if (pl->proto == PROTO_TERMINAL) in_len = 3;
		break;
	case CMD_TRANSMIT:
		if (pl->proto == PROTO_WINCHESTER)    { in_len = 5; out_len = 2; }
		else if (pl->proto == PROTO_FLOPPY)   { in_len = 4; out_len = 3; }
		else if (pl->proto == PROTO_TERMINAL) { in_len = 10; }
		else runnable = 0;
		break;
	case CMD_ABORT:
		if (pl->proto != PROTO_FLOPPY) runnable = 0;
		break;
	}
	if (!runnable) { int_enqueue(rt->irq_reject, log_n); return; }

	if ((pl->status & rt->fail_pos) || (rt->fail_neg && !(pl->status & rt->fail_neg))) {
		int_enqueue(rt->irq_reject, log_n);
		return;
	}

	if (cmd == CMD_STATUS) {
		u16 st = pl->status;
		int_enqueue(mem_write(0, arg, &st, 1) ? IRQ_ISTRE : IRQ_INPAO, log_n);
		return;
	}

	if (in_len && !mem_read(0, arg, data, in_len)) { int_enqueue(IRQ_INPAO, log_n); return; }

	switch (cmd) {
	case CMD_ATTACH:
		pl->status |= LSTATE_ATTACHED;
		irq = IRQ_IDOLI;
		break;
	case CMD_DETACH:
		pl->status &= ~LSTATE_ATTACHED;
		irq = IRQ_IODLI;
		break;
	case CMD_TRANSMIT:
		if (pl->proto == PROTO_WINCHESTER) {
			if ((u32)llines[log_n] == WINCH_LINE) irq = winch_transmit(pl, data, data + in_len);
			else { data[in_len] = 0; data[in_len + 1] = WS_NOT_READY; irq = IRQ_ITRER; }
		} else if (pl->proto == PROTO_FLOPPY) {
			u32 op = (data[0] >> 8) & 7;
			if (op < 1 || op > 4) irq = IRQ_INTRA;      // no drive: "no disc"
			else irq = IRQ_ITRER;
			data[in_len] = 0; data[in_len + 1] = 0x8000; data[in_len + 2] = 0;
		} else irq = IRQ_INTRA;                         // terminal: nothing is connected
		break;
	default:                                            // abort (floppy)
		irq = IRQ_INABT;
		break;
	}

	if (out_len && irq != IRQ_INPAO) {
		if (!mem_write(0, arg + in_len, data + in_len, out_len)) irq = IRQ_INPAO;
	}
	int_enqueue(irq, log_n);
}

static void command(u32 c)
{
	u32 cmd = (c >> 24) & 15, log_n = (c >> 16) & 255, arg = c & 0xffff;
	switch (cmd) {
	case CMD_REQUEUE:  cmd_requeue(); break;
	case CMD_STATUS: case CMD_TRANSMIT: case CMD_ATTACH: case CMD_DETACH: case CMD_ABORT:
		cmd_line(cmd, log_n, arg); break;
	case CMD_SETCFG:   cmd_setcfg(arg); break;
	case CMD_TEST:     int_enqueue(IRQ_IWYTE, 0); break;
	case CMD_ERR_0:    int_enqueue(IRQ_IEPS0, 0); break;
	case CMD_ERR_6:    int_enqueue(IRQ_IEPS6, 0); break;
	case CMD_ERR_7:    int_enqueue(IRQ_IEPS7, 0); break;
	case CMD_ERR_8:    int_enqueue(IRQ_IEPS8, 0); break;
	case CMD_ERR_C:    int_enqueue(IRQ_IEPSC, 0); break;
	case CMD_ERR_D:    int_enqueue(IRQ_IEPSD, 0); break;
	case CMD_ERR_E:    int_enqueue(IRQ_IEPSE, 0); break;
	case CMD_ERR_F:    int_enqueue(IRQ_IEPSF, 0); break;
	}
}

void main(void)
{
	lines_deinit();
	configured = 0;
	intq_head = intq_cnt = 0;

	// start-up: the real MULTIX checks its ROM and RAM for 716 ms
	delay_us((STATUS & ST_FAST) ? 30000 : 716000);
	CTRL = 1;
	int_enqueue(IRQ_IWYZE, 0);

	for (;;) {
		u32 st = STATUS;
		if (st & ST_PUSH) { CTRL = 2; int_push(); }
		if (st & ST_CMD) command(CMD);
	}
}
