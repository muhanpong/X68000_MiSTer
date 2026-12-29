// SPDX-License-Identifier: GPL-3.0-or-later
// The X68030's SCSI IOCS (IPLROM30.DAT, run by Musashi) against the RTL:
// mb89352 + x68030_int1 + diskemu (scsi_top.v, Verilated).
//
// The CPU calls the ROM's SCSI IOCS entry directly (as trap #15 _SCSIDRV
// does) and the harness checks the results against the disk images that it
// serves through diskemu's MiSTer image interface.  Around the CPU it models
// what the ROM's SCSI code touches: RAM, the SRAM SCSI settings, MFP Timer C
// (the ROM's 50 us wait counter), DMAC channel 1 and _B_INTVCS.  Every other
// I/O access is reported.  Last, the SPC's interrupt with SCTL IE set (which
// the IPL does not use) is checked on the RTL alone.
//
// Time: clk is the core's 40 MHz sysclk; the CPU runs 1.6 clocks per cycle
// (25 MHz).  The SPC's selection timer (TICK) and Timer C (TCDR_DIV) are
// both sped up about 250 times so the waits stay in proportion.

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <string>
#include <vector>
#include "Vscsi_top.h"
#include "verilated.h"
extern "C" {
#include "m68k.h"
}

#ifndef TCDR_DIV
#define TCDR_DIV 8		// clocks per Timer C count (real: 2000)
#endif
#ifndef WAITMAX
#define WAITMAX 0x3fff	// scsi_top's WAITMAX
#endif

static Vscsi_top *top;
static uint64_t ticks;
static int fails, checks;
static bool verbose, stopfail;

#define CHECK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL: " __VA_ARGS__); printf("\n"); \
	if (stopfail) exit(1); } } while (0)

// ---------------------------------------------------------------- memory
static uint8_t mem[1 << 24];
static const uint32_t MAGIC = 0x6000;	// return address of a test call (bra.s *)
static const uint32_t TRAPF = 0x7000;	// trap #15: _B_INTVCS (rte)
static const uint32_t UNEXP = 0x7100;	// every other vector (bra.s *)
static const uint32_t SPCINT = 0xffcec0;	// the ROM's SPC interrupt routine

// ---------------------------------------------------------------- images (x68_media)
struct Img { std::vector<uint8_t> d; };
static Img img[8];
static uint8_t init_byte(int slot, uint32_t off) {
	return (uint8_t)((off * 7) ^ ((off >> 9) * 37) ^ (slot * 91) ^ (off >> 13));
}
static struct {
	int st, slot, i, cnt;
	bool wr;
	uint32_t blk;
	int n;			// bytes
	int nrd, nwr;
} md;

static void media_step() {
	switch (md.st) {
	case 0: {
		uint8_t rq = (top->mist_rd | top->mist_wr) & 0xfc;
		if (!top->rstn || !rq) break;
		int n = 2;
		while (!((rq >> n) & 1)) n++;
		md.slot = n;
		md.wr = !((top->mist_rd >> n) & 1);
		md.blk = top->mist_lba;
		md.n = 512 * (top->mist_blkcnt + 1);
		top->mist_ack |= 1 << n;
		if (verbose) printf("  media: %s slot %d block %u\n", md.wr ? "write" : "read", n, md.blk);
		if (md.wr) { md.st = 3; md.i = 0; md.cnt = 0; md.nwr++; }
		else { md.st = 1; md.cnt = 200; md.nrd++; }
		break; }
	case 1:		// read: wait, then per byte address and data, buffwr a clock later
		if (--md.cnt == 0) { md.st = 2; md.i = 0; md.cnt = 0; }
		break;
	case 2: {
		std::vector<uint8_t> &d = img[md.slot].d;
		uint32_t off = md.blk * 512 + md.i;
		switch (md.cnt++) {
		case 1:
			top->mist_buffaddr = md.i;
			top->mist_buffdout = off < d.size() ? d[off] : 0;
			break;
		case 2: top->mist_buffwr = 1; break;
		case 3:
			top->mist_buffwr = 0;
			md.cnt = 0;
			if (++md.i == md.n) { md.st = 4; md.cnt = 8; top->mist_ack &= ~(1 << md.slot); }
			break;
		}
		break; }
	case 3: {	// write: per byte address, data sampled 3 clocks later
		std::vector<uint8_t> &d = img[md.slot].d;
		if (md.cnt == 0) top->mist_buffaddr = md.i;
		if (++md.cnt == 3) {
			uint32_t off = md.blk * 512 + md.i;
			if (off < d.size()) d[off] = top->mist_buffdin;
			md.cnt = 0;
			if (++md.i == md.n) { md.st = 5; md.cnt = 200; }
		}
		break; }
	case 5:
		if (--md.cnt == 0) { md.st = 4; md.cnt = 8; top->mist_ack &= ~(1 << md.slot); }
		break;
	case 4:
		if (--md.cnt == 0) md.st = 0;
		break;
	}
}

static void tick() {
	top->clk = 0; top->eval();
	top->clk = 1; top->eval();
	ticks++;
	media_step();
}
static void ticks_n(int n) { while (n-- > 0) tick(); }

static void mount(int slot, uint32_t size) {
	img[slot].d.resize(size);
	for (uint32_t i = 0; i < size; i++) img[slot].d[i] = init_byte(slot, i);
	top->mist_imgsize = size;
	ticks_n(2);
	top->mist_mounted |= 1 << slot;
	ticks_n(4);
	top->mist_mounted &= ~(1 << slot);
	ticks_n(8);
}

// ---------------------------------------------------------------- SPC accesses
static int dreg_timeouts;
static uint8_t spc_io(int reg, bool wr, uint8_t d) {
	top->cs = 1; top->addr = reg; top->rd = !wr; top->wr = wr; top->wdat = d;
	int n = 0;
	do { tick(); n++; } while (n < 2 || top->iowait);
	if (n >= WAITMAX) { dreg_timeouts++; if (verbose) printf("  DREG wait ran out (%s)\n", wr ? "write" : "read"); }
	uint8_t r = top->rdat;
	tick();
	top->cs = 0; top->rd = 0; top->wr = 0;
	ticks_n(4);
	return r;
}

// ---------------------------------------------------------------- DMAC channel 1
static uint8_t dmac[64];
static int dma_runs, dma_bytes;
static uint8_t rd8(uint32_t a);
static void wr8(uint32_t a, uint8_t v);

static void dma_run() {
	uint8_t ocr = dmac[5];
	bool in = ocr & 0x80;
	bool ext = (ocr & 3) == 2;
	uint32_t mar = (dmac[12] << 24) | (dmac[13] << 16) | (dmac[14] << 8) | dmac[15];
	uint32_t dar = (dmac[20] << 24) | (dmac[21] << 16) | (dmac[22] << 8) | dmac[23];
	int mtc = (dmac[10] << 8) | dmac[11];
	if (verbose) printf("  dma: %s %d bytes MAR %06x DAR %06x DCR %02x OCR %02x SCR %02x\n",
		in ? "in" : "out", mtc, mar, dar, dmac[4], ocr, dmac[6]);
	dma_runs++;
	dmac[0] |= 0x08;
	while (mtc > 0) {
		if (ext) {
			int w = 0;
			while (!top->dreq && w < 4000000) { tick(); w++; }
			if (!top->dreq) { printf("  dma: no REQ\n"); dmac[1] = 0x01; dmac[0] |= 0x10; break; }
		}
		if (in) wr8(mar, rd8(dar));
		else wr8(dar, rd8(mar));
		if ((dmac[6] & 0x0c) == 0x04) mar++;
		if ((dmac[6] & 0x03) == 0x01) dar++;
		mtc--;
		dma_bytes++;
		tick();
	}
	dmac[10] = mtc >> 8; dmac[11] = mtc;
	dmac[12] = mar >> 24; dmac[13] = mar >> 16; dmac[14] = mar >> 8; dmac[15] = mar;
	dmac[0] = (dmac[0] & ~0x08) | 0x80;
	dmac[7] &= ~0x80;
}

// ---------------------------------------------------------------- the bus
static std::vector<uint32_t> unexpected;
static void io_note(uint32_t a, bool wr) {
	for (uint32_t u : unexpected) if (u == (a | (wr ? 0x80000000u : 0))) return;
	unexpected.push_back(a | (wr ? 0x80000000u : 0));
	printf("  unexpected I/O %s %06x\n", wr ? "write" : "read", a);
}

static uint8_t rd8(uint32_t a) {
	a &= 0xffffff;
	if (a >= 0xe96020 && a < 0xe96040) return (a & 1) ? spc_io((a >> 1) & 15, false, 0) : 0xff;
	if (a >= 0xe84040 && a < 0xe84080) return dmac[a & 63];
	if (a == 0xe88023) return 200 - (uint8_t)((ticks / TCDR_DIV) % 200);
	if (a >= 0xe00000 && a < 0xed0000) { io_note(a, false); return 0xff; }
	return mem[a];
}
static void wr8(uint32_t a, uint8_t v) {
	a &= 0xffffff;
	if (a >= 0xe96020 && a < 0xe96040) { if (a & 1) spc_io((a >> 1) & 15, true, v); return; }
	if (a >= 0xe84040 && a < 0xe84080) {
		int r = a & 63;
		if (r == 0) {				// CSR: write 1 to clear; clearing ERR clears CER
			dmac[0] &= ~v;
			if (v & 0x10) dmac[1] = 0;
			return;
		}
		dmac[r] = v;
		if (r == 7 && (v & 0x80)) dma_run();
		// SAB: a transfer here has always ended (dma_run runs it through), so
		// an abort finds the channel idle and does nothing
		if (r == 7 && (v & 0x10)) dmac[7] = 0;
		return;
	}
	if (a == 0xe8e00d) return;	// SRAM write enable
	if (a >= 0xe00000 && a < 0xed0000) { io_note(a, true); return; }
	if (a >= 0xfe0000) return;	// ROM
	mem[a] = v;
}

extern "C" {
unsigned int m68k_read_memory_8(unsigned int a) { return rd8(a); }
unsigned int m68k_read_memory_16(unsigned int a) { return (rd8(a) << 8) | rd8(a + 1); }
unsigned int m68k_read_memory_32(unsigned int a) {
	return (m68k_read_memory_16(a) << 16) | m68k_read_memory_16(a + 2);
}
void m68k_write_memory_8(unsigned int a, unsigned int v) { wr8(a, v); }
void m68k_write_memory_16(unsigned int a, unsigned int v) { wr8(a, v >> 8); wr8(a + 1, v); }
void m68k_write_memory_32(unsigned int a, unsigned int v) {
	m68k_write_memory_16(a, v >> 16); m68k_write_memory_16(a + 2, v);
}
unsigned int m68k_read_disassembler_8(unsigned int a) { return mem[a & 0xffffff]; }
unsigned int m68k_read_disassembler_16(unsigned int a) {
	a &= 0xffffff; return (mem[a] << 8) | mem[a + 1];
}
unsigned int m68k_read_disassembler_32(unsigned int a) {
	return (m68k_read_disassembler_16(a) << 16) | m68k_read_disassembler_16(a + 2);
}
}

static uint32_t rmem32(uint32_t a) { return (mem[a] << 24) | (mem[a + 1] << 16) | (mem[a + 2] << 8) | mem[a + 3]; }
static void wmem32(uint32_t a, uint32_t v) { mem[a] = v >> 24; mem[a + 1] = v >> 16; mem[a + 2] = v >> 8; mem[a + 3] = v; }

// ---------------------------------------------------------------- CPU hooks
static bool done, stuck;
static int spc_ints, iacks;

static void instr_hook(unsigned int pc) {
	pc &= 0xffffff;
	if (pc == MAGIC) { done = true; m68k_end_timeslice(); }
	else if (pc == TRAPF) {
		uint32_t d0 = m68k_get_reg(NULL, M68K_REG_D0), d1 = m68k_get_reg(NULL, M68K_REG_D1);
		if ((d0 & 0xff) == 0x80) {		// _B_INTVCS
			uint32_t v = (d1 & 0xffff) * 4, a1 = m68k_get_reg(NULL, M68K_REG_A1);
			m68k_set_reg(M68K_REG_D0, rmem32(v));
			wmem32(v, a1);
			if (verbose) printf("  _B_INTVCS %04x -> %06x\n", d1 & 0xffff, a1);
		} else printf("  trap #15 d0=%02x not modelled\n", d0 & 0xff);
	} else if (pc == UNEXP) {
		printf("  unexpected exception (stacked PC %06x)\n", rmem32(m68k_get_reg(NULL, M68K_REG_SP) + 2));
		stuck = true; m68k_end_timeslice();
	} else if (pc == SPCINT) spc_ints++;
}

static int int_ack(int level) {
	int v = top->vect1;
	if (level != 1) return M68K_INT_ACK_SPURIOUS;
	top->iack1 = 1; top->ivack1 = v;
	ticks_n(4);		// a sys_ce for x68030_int1
	top->iack1 = 0;
	iacks++;
	m68k_set_irq(0);
	return v;
}

// ---------------------------------------------------------------- calls
static double tpc = 1.6;	// clocks per CPU cycle
static uint32_t call(uint32_t d1, uint32_t d2, uint32_t d3, uint32_t d4, uint32_t d5, uint32_t a1,
		uint64_t limit = 4000000) {	// the longest call here takes about 330,000
	uint32_t sp = 0x80000 - 4;
	wmem32(sp, MAGIC);
	m68k_set_reg(M68K_REG_SP, sp);
	m68k_set_reg(M68K_REG_D0, 0xf5);
	m68k_set_reg(M68K_REG_D1, d1);
	m68k_set_reg(M68K_REG_D2, d2);
	m68k_set_reg(M68K_REG_D3, d3);
	m68k_set_reg(M68K_REG_D4, d4);
	m68k_set_reg(M68K_REG_D5, d5);
	m68k_set_reg(M68K_REG_A1, a1);
	m68k_set_reg(M68K_REG_SR, 0x2000);
	m68k_set_reg(M68K_REG_PC, 0xffccb8);
	done = stuck = false;
	uint64_t t0 = ticks;
	double target = (double)ticks;
	while (!done && !stuck && ticks - t0 < limit) {
		int c = m68k_execute(1);
		target += c * tpc;
		while ((double)ticks < target) tick();
		m68k_set_irq(top->int1 ? 1 : 0);
	}
	if (!done) {
		printf("  call $%02x did not return (PC %06x, %s)\n", d1, m68k_get_reg(NULL, M68K_REG_PC),
			stuck ? "exception" : "time limit");
		return 0xdeadbeef;
	}
	if (verbose) printf("  call $%02x: d0 %08x, %llu clocks\n", d1, m68k_get_reg(NULL, M68K_REG_D0),
		(unsigned long long)(ticks - t0));
	return m68k_get_reg(NULL, M68K_REG_D0);
}

enum { S_RESET = 0x00, S_INQUIRY = 0x20, S_READ = 0x21, S_WRITE = 0x22, S_TESTUNIT = 0x24,
	S_READCAP = 0x25, S_READEXT = 0x26, S_WRITEEXT = 0x27, S_REQUEST = 0x2c,
	BS_SELECT = 0x01, BS_CMDOUT = 0x03, BS_STSIN = 0x06, BS_MSGIN = 0x07, BS_DATAINI = 0x0b, BS_DATAOUTI = 0x0c };
static const uint32_t BUF = 0x10000, BUF2 = 0x40000;

static int slot_of(int id) { return id == 0 ? 2 : id + 2; }

static void check_read(const char *what, int id, uint32_t blk, uint32_t n, uint32_t buf) {
	std::vector<uint8_t> &d = img[slot_of(id)].d;
	int bad = 0, first = -1;
	for (uint32_t i = 0; i < n * 512; i++)
		if (mem[buf + i] != d[blk * 512 + i]) { if (first < 0) first = i; bad++; }
	CHECK(bad == 0, "%s ID%d block %u x%u: %d bytes differ, first at %d (got %02x want %02x)", what, id, blk, n,
		bad, first, first >= 0 ? mem[buf + first] : 0, first >= 0 ? d[blk * 512 + first] : 0);
}

static void run_mode(uint8_t mode, const char *name) {
	printf("== SRAM $ED0070 = $%02x (%s)\n", mode, name);
	mem[0xed0070] = mode;
	int dr0 = dma_runs, db0 = dma_bytes, si0 = spc_ints;
	uint32_t r;

	r = call(S_RESET, 0, 0, 0, 0, 0);
	CHECK(r != 0xdeadbeef, "_S_RESET returned");
	CHECK(spc_ints > si0, "_S_RESET: the SPC interrupt (bus reset) reached the ROM's handler");
	CHECK(spc_io(4, false, 0) == 0, "_S_RESET: INTS clear after the handler");
	CHECK(spc_io(0, false, 0) == (1 << (mode & 7)), "_S_RESET: BDID = ID %d", mode & 7);

	r = call(S_TESTUNIT, 0, 0, 0, 0, 0);
	CHECK(r == 0, "_S_TESTUNIT ID0 = %08x", r);
	r = call(S_TESTUNIT, 0, 0, 1, 0, 0);
	CHECK(r == 0xffffffff, "_S_TESTUNIT ID1 (absent) = %08x", r);
	r = call(S_TESTUNIT, 0, 0, 2, 0, 0);
	CHECK(r == 0, "_S_TESTUNIT ID2 = %08x", r);
	r = call(S_TESTUNIT, 0, 0, 6, 0, 0);
	CHECK(r == 0xffffffff, "_S_TESTUNIT ID6 (absent) = %08x", r);

	memset(mem + BUF, 0xcc, 64);
	r = call(S_INQUIRY, 0, 36, 0, 0, BUF);
	CHECK(r == 0, "_S_INQUIRY ID0 = %08x", r);
	CHECK(mem[BUF] == 0x00, "_S_INQUIRY ID0: device type %02x", mem[BUF]);
	if (verbose || r) printf("  inquiry: %02x %02x %02x %02x %02x '%.8s' '%.16s'\n", mem[BUF], mem[BUF + 1],
		mem[BUF + 2], mem[BUF + 3], mem[BUF + 4], mem + BUF + 8, mem + BUF + 16);

	for (int id : {0, 2}) {
		memset(mem + BUF, 0xcc, 16);
		r = call(S_READCAP, 0, 0, id, 0, BUF);
		uint32_t last = rmem32(BUF), bl = rmem32(BUF + 4);
		uint32_t want = img[slot_of(id)].d.size() / 512 - 1;
		CHECK(r == 0 && last == want && bl == 512, "_S_READCAP ID%d = %08x: last %u (want %u), length %u",
			id, r, last, want, bl);
	}

	struct { int cmd, id; uint32_t blk, n; } rds[] = {
		{S_READ, 0, 5, 1}, {S_READ, 0, 10, 3}, {S_READEXT, 0, 100, 17}, {S_READEXT, 2, 3, 2},
		{S_READ, 2, 200, 1}, {S_READEXT, 0, 2047, 1},
	};
	for (auto &t : rds) {
		memset(mem + BUF, 0xcc, t.n * 512 + 16);
		r = call(t.cmd, t.blk, t.n, t.id, 1, BUF);
		CHECK(r == 0, "%s ID%d block %u x%u = %08x", t.cmd == S_READ ? "_S_READ" : "_S_READEXT", t.id, t.blk, t.n, r);
		check_read(t.cmd == S_READ ? "_S_READ" : "_S_READEXT", t.id, t.blk, t.n, BUF);
		CHECK(mem[BUF + t.n * 512] == 0xcc, "read past the end of the buffer");
	}

	// writes: data the image does not hold, then read back and look at the image
	struct { int cmd, id; uint32_t blk, n; } wrs[] = {
		{S_WRITE, 0, 20, 2}, {S_WRITEEXT, 2, 7, 5}, {S_WRITEEXT, 0, 300, 9},
	};
	int k = mode;
	for (auto &t : wrs) {
		for (uint32_t i = 0; i < t.n * 512; i++) mem[BUF2 + i] = (uint8_t)(i * 13 + k * 101 + t.blk + (i >> 9) * 5);
		r = call(t.cmd, t.blk, t.n, t.id, 1, BUF2);
		const char *nm = t.cmd == S_WRITE ? "_S_WRITE" : "_S_WRITEEXT";
		CHECK(r == 0, "%s ID%d block %u x%u = %08x", nm, t.id, t.blk, t.n, r);
		ticks_n(20000);
		std::vector<uint8_t> &d = img[slot_of(t.id)].d;
		int bad = 0;
		for (uint32_t i = 0; i < t.n * 512; i++) if (d[t.blk * 512 + i] != mem[BUF2 + i]) bad++;
		CHECK(bad == 0, "%s ID%d block %u x%u: image has %d bytes wrong", nm, t.id, t.blk, t.n, bad);
		memset(mem + BUF, 0xcc, t.n * 512);
		r = call(S_READEXT, t.blk, t.n, t.id, 1, BUF);
		CHECK(r == 0, "read back = %08x", r);
		check_read("read back", t.id, t.blk, t.n, BUF);
	}

	memset(mem + BUF, 0xcc, 32);
	r = call(S_REQUEST, 0, 4, 0, 0, BUF);
	CHECK(r == 0, "_S_REQUEST ID0 = %08x", r);
	if (verbose || r) printf("  sense: %02x %02x %02x %02x\n", mem[BUF], mem[BUF + 1], mem[BUF + 2], mem[BUF + 3]);

	bool soft = mode & 0x10;
	CHECK(soft ? dma_runs == dr0 : dma_runs > dr0, "%s: %d DMAC transfers, %d bytes", name, dma_runs - dr0,
		dma_bytes - db0);
	printf("  %d DMAC transfers (%d bytes), %d SPC interrupts, %llu clocks so far\n", dma_runs - dr0,
		dma_bytes - db0, spc_ints - si0, (unsigned long long)ticks);
}

// Calls for more data than the disk has: it sends what there is (36 bytes for an
// INQUIRY) and goes on to Status.  The ROM takes eight bytes at a time and looks
// at INTS in between, so the end must be reported with one to seven bytes left
// in the FIFO; it does not read those.  Up to 36 every byte must arrive, and
// eight that wait in the FIFO as the phase changes must arrive too.
static void run_short(uint8_t mode) {
	mem[0xed0070] = mode;
	uint8_t want[36];
	memset(mem + BUF, 0xcc, 300);
	uint32_t r = call(S_INQUIRY, 0, 36, 0, 0, BUF);
	memcpy(want, mem + BUF, 36);
	CHECK(r == 0 && want[8] == 'M' && want[35] == '0', "_S_INQUIRY of 36 bytes = %08x", r);
	uint32_t ret = 0; uint64_t most = 0; int least = 36;
	for (int len = 1; len < 256; len++) {
		if (len > 72 && len != 96 && len != 100 && len != 128 && len != 252 && len != 255) continue;
		memset(mem + BUF, 0xcc, 300);
		uint64_t t = ticks;
		r = call(S_INQUIRY, 0, len, 0, 0, BUF);
		t = ticks - t;
		int k = 0, have = len < 36 ? len : 36;
		while (k < have && mem[BUF + k] == want[k]) k++;
		CHECK(r != 0xdeadbeef, "_S_INQUIRY of %d bytes returned (mode $%02x)", len, mode);
		if (len <= 36) CHECK(r == 0 && k == len, "_S_INQUIRY of %d bytes = %08x, %d right (mode $%02x)", len, r, k, mode);
		else {
			CHECK(k >= 32, "_S_INQUIRY of %d bytes: %d right (mode $%02x)", len, k, mode);
			if (k < least) least = k;
			if (t > most) most = t;
			ret |= r;
		}
		CHECK(mem[BUF + len] == 0xcc, "_S_INQUIRY of %d bytes wrote past the end (mode $%02x)", len, mode);
		memset(mem + BUF, 0xcc, 16);
		r = call(S_READCAP, 0, 0, 0, 0, BUF);
		CHECK(r == 0 && rmem32(BUF) == img[2].d.size() / 512 - 1, "_S_READCAP after it = %08x: %08x", r, rmem32(BUF));
	}
	r = call(S_READEXT, 100, 3, 0, 1, BUF);
	CHECK(r == 0, "_S_READEXT after them = %08x", r);
	check_read("_S_READEXT after them", 0, 100, 3, BUF);
	printf("== short answers, mode $%02x: 36 bytes sent, at least %d stored, return value %08x, at most %llu clocks\n",
		mode, least, ret, (unsigned long long)most);
}

// The same one call per phase, with a command that moves fewer bytes than the
// data call is told to: 8 or 24 bytes in, where a full FIFO waits as the disk
// goes on to Status, and a block out with eight bytes too many, which stay in
// the FIFO.  At three speeds of the processor.
static void run_short_raw() {
	static const uint8_t cap[10] = {0x25}, inq[6] = {0x12, 0, 0, 0, 24, 0}, wr[10] = {0x2a, 0, 0, 0, 0, 40, 0, 0, 1, 0};
	const double normal = tpc;
	uint8_t want[2][24];
	mem[0xed0070] = 0x07;
	call(S_READCAP, 0, 0, 0, 0, BUF); memcpy(want[0], mem + BUF, 8);
	call(S_INQUIRY, 0, 24, 0, 0, BUF); memcpy(want[1], mem + BUF, 24);
	for (double t : {0.4, normal, 12.0}) for (int k = 0; k < 3; k++) {
		static const char *nm[] = {"READ CAPACITY, 8 of 16 bytes", "INQUIRY, 24 of 40 bytes", "WRITE, 512 of 520 bytes"};
		const uint8_t *cdb = k == 0 ? cap : k == 1 ? inq : wr;
		int cl = k == 1 ? 6 : 10, n = k == 0 ? 16 : k == 1 ? 40 : 520, have = k == 0 ? 8 : 24;
		tpc = t;
		memcpy(mem + BUF2, cdb, cl);
		memset(mem + BUF, 0xcc, 64);
		uint32_t r = call(BS_SELECT, 0, 0, 0, 0, 0);
		CHECK(r == 0, "%s: _S_SELECT = %08x (%.1f)", nm[k], r, t);
		r = call(BS_CMDOUT, 0, cl, 0, 0, BUF2);
		CHECK(r == 0, "%s: _S_CMDOUT = %08x (%.1f)", nm[k], r, t);
		if (k == 2) for (int i = 0; i < n; i++) mem[BUF + i] = (uint8_t)(i * 7 + (i >> 8) + (int)(t * 10));
		int to = dreg_timeouts;
		r = call(k == 2 ? BS_DATAOUTI : BS_DATAINI, 0, n, 0, 0, BUF);
		CHECK(r != 0xdeadbeef, "%s: the data call returned (%.1f)", nm[k], t);
		// the ROM writes eight bytes without a look at INTS: those that come after
		// the disk has ended the block find no room and wait their longest (WAITMAX)
		CHECK(dreg_timeouts - to <= (k == 2 ? 8 : 0), "%s: %d DREG waits ran out (%.1f)", nm[k], dreg_timeouts - to, t);
		dreg_timeouts = to;
		if (k < 2) CHECK(!memcmp(mem + BUF, want[k], have) && mem[BUF + have] == 0xcc, "%s: the bytes stored (%.1f)", nm[k], t);
		uint32_t s = call(BS_STSIN, 0, 0, 0, 0, BUF2 + 16), m = call(BS_MSGIN, 0, 0, 0, 0, BUF2 + 17);
		CHECK(s == 0 && m == 0 && mem[BUF2 + 16] == 0 && mem[BUF2 + 17] == 0, "%s: status %08x %02x, message %08x %02x (%.1f)",
			nm[k], s, mem[BUF2 + 16], m, mem[BUF2 + 17], t);
		if (k == 2) {
			ticks_n(20000);
			CHECK(!memcmp(&img[2].d[40 * 512], mem + BUF, 512), "%s: the block in the image (%.1f)", nm[k], t);
		}
		r = call(S_TESTUNIT, 0, 0, 0, 0, 0);
		CHECK(r == 0, "%s: _S_TESTUNIT after it = %08x (%.1f)", nm[k], r, t);
	}
	tpc = normal;
	printf("== short data phases, one call a phase, three processor speeds\n");
}

// The SPC with SCTL IE set, as an interrupt-driven driver runs it (the IPL
// enables only Reset Condition), on the RTL alone.  Reset Condition raises
// level 1; after the acknowledge, a selection Time Out joins it while the line
// is still high (no new edge for INTcont's edge latch).  Clearing Reset
// Condition alone must raise level 1 again for the Time Out.
static int ack1() {
	int v = top->vect1;
	top->iack1 = 1; top->ivack1 = v;
	ticks_n(4);
	top->iack1 = 0;
	ticks_n(16);
	return v;
}
static bool wait_int1(int n) {
	for (int i = 0; i < n && !top->int1; i++) tick();
	return top->int1;
}
// The IPL's SCSI boot first tests its own ID ($ED0070 & 7): a Select with only the
// initiator's bit in TEMP, tried twice, each ending in Time Out, so the call gives -1.
// Try it at a few CPU speeds (the Time Out lands at other points of the driver's
// INTS / SSTS loop), then check at register level that SPC Busy and SEL stay on
// over a Time Out until it is cleared, as the driver expects.
static void own_id_select() {
	printf("== Select of the SPC's own ID\n");
	mem[0xed0070] = 0x07;
	uint32_t r = call(S_RESET, 0, 0, 0, 0, 0);
	CHECK(r != 0xdeadbeef, "_S_RESET returned");
	double tpc0 = tpc;
	int bad = 0;
	for (int k = 0; k < 12; k++) {
		tpc = 1.6 + 0.037 * k;
		r = call(S_TESTUNIT, 0, 0, 7, 0, 0);
		if (r != 0xffffffff) { bad++; printf("  CPU at %.3f clocks a cycle: %08x\n", tpc, r); }
	}
	tpc = tpc0;
	CHECK(bad == 0, "_S_TESTUNIT own ID 7: %d of 12 did not end in Time Out", bad);

	spc_io(11, true, 0x80);								// TEMP: the SPC's own bit only
	spc_io(12, true, 0x00); spc_io(13, true, 0x02); spc_io(14, true, 0x00);	// 2 x 512 SPC clocks
	spc_io(4, true, 0xff);
	spc_io(2, true, 0x20);								// Select
	CHECK(spc_io(6, false, 0) & 0x20, "Select running: SPC Busy");
	int n = 0;
	while (!(spc_io(4, false, 0) & 0x04) && n < 100000) n++;
	CHECK(n < 100000, "Select of nobody: Time Out");
	CHECK(spc_io(6, false, 0) & 0x20, "Time Out pending: SPC Busy still on");
	CHECK(spc_io(5, false, 0) & 0x10, "Time Out pending: SEL still on");
	spc_io(4, true, 0x04);								// clear it, counter at 0: SEL goes
	CHECK(!(spc_io(6, false, 0) & 0x20), "Time Out cleared: SPC Busy off");
	CHECK(!(spc_io(5, false, 0) & 0x10), "Time Out cleared: SEL off");
	CHECK(spc_io(4, false, 0) == 0, "Time Out cleared: INTS 0");
}

// One SCSI command through the ROM's phase calls (_S_SELECT, _S_CMDOUT, _S_DATAIN,
// _S_STSIN, _S_MSGIN), with a CDB of our own: the block calls above never set a LUN.
// Returns the status byte, or -1 if a call failed.
enum { S_SELECT = 0x01, S_CMDOUT = 0x03, S_DATAIN = 0x04, S_STSIN = 0x06, S_MSGIN = 0x07 };
static int raw_cmd(int id, std::vector<uint8_t> cdb, uint32_t in = 0) {
	const uint32_t C = 0x9000, ST = 0x9100;
	for (size_t i = 0; i < cdb.size(); i++) mem[C + i] = cdb[i];
	memset(mem + BUF, 0xcc, in + 16);
	mem[ST] = mem[ST + 1] = 0xcc;
	uint32_t r[5] = {0, 0, 0, 0, 0};
	r[0] = call(S_SELECT, 0, 0, id, 0, 0);
	if (!r[0]) r[1] = call(S_CMDOUT, 0, cdb.size(), 0, 0, C);
	if (!r[0] && in) r[2] = call(S_DATAIN, 0, in, 0, 0, BUF);
	if (!r[0]) r[3] = call(S_STSIN, 0, 0, 0, 0, ST);
	if (!r[0]) r[4] = call(S_MSGIN, 0, 0, 0, 0, ST + 1);
	ticks_n(200);
	if (r[0] | r[1] | r[2] | r[3] | r[4]) {
		printf("  raw command %02x %02x: %08x %08x %08x %08x %08x\n", cdb[0], cdb[1], r[0], r[1], r[2], r[3], r[4]);
		return -1;
	}
	return mem[ST];
}
#ifndef LUN0_ONLY
#define LUN0_ONLY 0
#endif
// LUNs other than 0: absent with diskemu's LUN0_ONLY (NetBSD probes LUN 1 after a disk
// at LUN 0, and would find eight disks); without it the LUN is ignored, as it always was.
static void lun_checks() {
	printf("== LUNs, diskemu with LUN0_ONLY %d\n", LUN0_ONLY);
	mem[0xed0070] = 0x17;
	call(S_RESET, 0, 0, 0, 0, 0);
	int st;
	for (int id : {0, 2}) {
		int slot = slot_of(id);
		for (int lun = 0; lun < 8; lun++) {
			uint8_t l = lun << 5;
			bool absent = LUN0_ONLY && lun;
			st = raw_cmd(id, {0x12, l, 0, 0, 36, 0}, 36);
			CHECK(st == 0 && mem[BUF] == (absent ? 0x7f : 0x00) && mem[BUF + 4] == 0x1f && !memcmp(mem + BUF + 16, "X68000", 6),
				"ID%d LUN%d INQUIRY: status %02x, data %02x .. %02x", id, lun, st, mem[BUF], mem[BUF + 4]);
			st = raw_cmd(id, {0x00, l, 0, 0, 0, 0});
			CHECK(st == (absent ? 2 : 0), "ID%d LUN%d TEST UNIT READY: status %02x", id, lun, st);
			for (uint32_t n : {18u, 4u, 8u}) {
				st = raw_cmd(id, {0x03, l, 0, 0, (uint8_t)n, 0}, n);
				uint8_t want[18] = {};
				if (absent) { want[0] = 0x70; want[2] = 5; want[7] = 10; want[12] = 0x25; }
				CHECK(st == 0 && !memcmp(mem + BUF, want, n) && mem[BUF + n] == 0xcc,
					"ID%d LUN%d REQUEST SENSE %u: status %02x, data %02x %02x %02x", id, lun, n, st, mem[BUF], mem[BUF + 1], mem[BUF + 2]);
			}
			int nrd = md.nrd, nwr = md.nwr;
			if (absent) {		// no data phase: READ, WRITE, READ CAPACITY, MODE SENSE
				std::vector<uint8_t> before = img[slot].d;
				std::vector<std::vector<uint8_t>> cs = {
					{0x08, l, 0, 3, 1, 0}, {0x0a, l, 0, 3, 1, 0}, {0x25, l, 0, 0, 0, 0, 0, 0, 0, 0},
					{0x28, l, 0, 0, 0, 3, 0, 0, 1, 0}, {0x2a, l, 0, 0, 0, 3, 0, 0, 1, 0},
					{0x1a, l, 4, 0, 36, 0}, {0x5a, l, 4, 0, 0, 0, 0, 0, 36, 0}, {0x1b, l, 0, 0, 1, 0}};
				for (auto &c : cs) {
					st = raw_cmd(id, c);
					CHECK(st == 2, "ID%d LUN%d command %02x: status %02x", id, lun, c[0], st);
				}
				ticks_n(20000);
				CHECK(md.nrd == nrd && md.nwr == nwr && img[slot].d == before, "ID%d LUN%d: the image was accessed", id, lun);
			} else {
				st = raw_cmd(id, {0x28, l, 0, 0, 0, (uint8_t)(40 + lun), 0, 0, 1, 0}, 512);
				CHECK(st == 0, "ID%d LUN%d READ(10): status %02x", id, lun, st);
				check_read("READ(10)", id, 40 + lun, 1, BUF);
			}
		}
		// LUN 0 is not disturbed by the refused ones
		CHECK(call(S_TESTUNIT, 0, 0, id, 0, 0) == 0, "ID%d _S_TESTUNIT after the LUN checks", id);
		CHECK(call(S_READEXT, 60, 2, id, 1, BUF) == 0, "ID%d _S_READEXT after the LUN checks", id);
		check_read("_S_READEXT after the LUN checks", id, 60, 2, BUF);
	}
}

static void int_reedge() {
	printf("== SPC interrupts with SCTL IE\n");
	spc_io(4, true, 0xff);
	spc_io(1, true, 0x01);					// SCTL: IE
	ticks_n(16);
	CHECK(!top->int1, "IE: level 1 with INTS clear");
	spc_io(2, true, 0x10);					// SCMD: RST, Reset Condition
	CHECK(wait_int1(64), "IE: Reset Condition does not raise level 1");
	int v = ack1();
	CHECK(v == 0x6c, "IE: vector %02x", v);
	spc_io(2, true, 0x00);
	ticks_n(64);
	CHECK(!top->int1, "IE: level 1 again without a new interrupt");
	spc_io(11, true, 0x82);					// TEMP: ID 1 (no target) and ID 7
	spc_io(12, true, 0); spc_io(13, true, 1); spc_io(14, true, 0);	// TC: one unit
	spc_io(2, true, 0x20);					// Select
	uint8_t ints = 0;
	for (int i = 0; i < 2000 && !((ints = spc_io(4, false, 0)) & 0x04); i++) ticks_n(8);
	CHECK(ints == 0x05, "IE: INTS %02x, want Reset Condition and Time Out", ints);
	CHECK(!top->int1, "IE: level 1 for a bit set while the line was high");
	spc_io(4, true, 0x01);					// clear Reset Condition only
	CHECK(wait_int1(64), "IE: Time Out still set after the INTS write does not raise level 1");
	ack1();
	spc_io(4, true, 0xff);					// Time Out cleared with TC 0: SEL goes
	ticks_n(64);
	ints = spc_io(4, false, 0);
	CHECK(!top->int1 && ints == 0 && !(spc_io(5, false, 0) & 0x10), "IE: not all clear (INTS %02x)", ints);
	spc_io(1, true, 0x10);					// SCTL as the IPL leaves it
}

int main(int argc, char **argv) {
	Verilated::commandArgs(argc, argv);
	setvbuf(stdout, NULL, _IOLBF, 0);
	const char *rom = getenv("IPLROM30");
	for (int i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "-v")) verbose = true;
		else if (!strcmp(argv[i], "-x")) stopfail = true;
		else if (argv[i][0] != '+') rom = argv[i];
	}
	if (!rom) { fprintf(stderr, "usage: Vscsi_top [-v] [-x] IPLROM30.DAT (or IPLROM30=...)\n-v: details, -x: stop at the first failure\n"); return 2; }
	FILE *f = fopen(rom, "rb");
	if (!f) { perror(rom); return 2; }
	size_t n = fread(mem + 0xfe0000, 1, 0x20000, f);
	fclose(f);
	if (n != 0x20000) { fprintf(stderr, "%s: %zu bytes, want 131072\n", rom, n); return 2; }
	if (rmem32(0xff933c) != 0xe96020) { fprintf(stderr, "%s: not IPL 1.3 (SPC base at $FF933C)\n", rom); return 2; }

	for (int v = 2; v < 256; v++) wmem32(v * 4, UNEXP);
	wmem32(0xbc, TRAPF);
	mem[TRAPF] = 0x4e; mem[TRAPF + 1] = 0x73;		// rte
	mem[UNEXP] = 0x60; mem[UNEXP + 1] = 0xfe;		// bra.s *
	mem[MAGIC] = 0x60; mem[MAGIC + 1] = 0xfe;
	mem[0xcbc] = 3;									// MPU: 68030
	mem[0xed006f] = 'V'; mem[0xed0071] = 0;

	top = new Vscsi_top;
	top->rstn = 0;
	ticks_n(16);
	top->rstn = 1;
	ticks_n(16);
	mount(2, 1 << 20);		// ID0: 1 MB
	mount(4, 256 << 10);	// ID2: 256 KB
	ticks_n(2000);

	m68k_init();
	m68k_set_cpu_type(M68K_CPU_TYPE_68030);
	m68k_set_instr_hook_callback(instr_hook);
	m68k_set_int_ack_callback(int_ack);
	wmem32(0, 0x80000); wmem32(4, MAGIC);
	m68k_pulse_reset();

	run_mode(0x07, "DMA, 256-byte chunks");
	run_mode(0x87, "DMA, block chunks");
	run_mode(0x27, "DMA burst, REQ1 from the SPC");
	run_mode(0x17, "program transfer");
	run_short_raw();
	for (int m : {0x07, 0x87, 0x27, 0x17}) run_short(m);
	lun_checks();
	own_id_select();
	int_reedge();

	CHECK(dreg_timeouts == 0, "%d DREG waits ran out", dreg_timeouts);
	CHECK(unexpected.empty(), "%zu unexpected I/O addresses", unexpected.size());
	printf("media: %d reads, %d writes; %d interrupt acknowledges\n", md.nrd, md.nwr, iacks);
	printf("%s: %d of %d checks failed\n", fails ? "FAIL" : "PASS", fails, checks);
	delete top;
	return fails ? 1 : 0;
}
