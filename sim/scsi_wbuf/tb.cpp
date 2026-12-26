// SPDX-License-Identifier: GPL-3.0-or-later
// Random SCSI commands to the five disks against a copy of their images; see
// run.sh.  The MiSTer side does what Main_MiSTer's user_io_poll does: asks
// hps_io for a request (command 16h), moves its blocks (17h, 18h) and, for a
// write, is away for the time the SD card takes (O_SYNC).
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <vector>
#include <algorithm>
#include "Vtop.h"
#include "verilated.h"
static Vtop *t; static uint64_t tk; static long fails, checks;
static uint64_t rs = 88172645463325252ull;
static uint32_t rnd() { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return rs >> 16; }
static uint32_t rnd(uint32_t n) { return rnd() % n; }
enum { D88, WB, XDF, SASI };				// D88 mode, the same with scsi_wbuf, XDF mode, D88 mode with a SASI disk
static int mode = WB;
static const int NB = 512;				// SD blocks a disk
static const int FB = 2400;				// ... a floppy (80 tracks, 15 sectors of 512 bytes)
static int NS = NB, bs = 512;			// SCSI blocks a disk, bytes a block
static std::vector<int> IDS = {0, 2, 3, 4, 5};
static int slot(int id) { return id ? id + 2 : 2; }
static std::vector<uint8_t> img[8], ref[8];
static int sdmax = 4000, only = 0; static long nreq, nblk, nrdreq, maxblk;
static int maxbad = 12;
#define BAD(...) do { if (++fails <= maxbad) { printf("%10.3f ms WRONG: ", tk / 40e3); printf(__VA_ARGS__); printf("\n"); } } while (0)

// ------------------------------------------------ the MiSTer program
static struct { int st, wait, n, i, op, disk, blks; uint32_t lba; std::vector<uint8_t> buf; bool strobe; } h;
static bool verbose;
static uint16_t dout_;
static void spi(uint16_t v) { t->hps_din = v; t->hps_strobe = 1; h.wait = 5 + rnd(6); }
static void hps() {
	t->hps_strobe = 0;
	if (h.wait > 0) { h.wait--; return; }
	dout_ = t->hps_dout;
	switch (h.st) {
	case 0: t->hps_enable = 1; h.wait = 3; h.st = 1; break;
	case 1: spi(0x16); h.st = 2; break;
	case 2:
		if (!(dout_ & 3) || !(dout_ & 0x8000)) { t->hps_enable = 0; h.wait = 20 + rnd(400); h.st = 0; break; }
		h.op = dout_ & 3; h.disk = dout_ >> 2 & 15; h.blks = (dout_ >> 9 & 63) + 1;
		if ((dout_ >> 6 & 7) != 2) BAD("block size");
		if (h.op == 3) BAD("read and write at once");
		spi(0); h.st = 3; break;
	case 3: spi(0); h.st = 4; break;
	case 4: h.lba = dout_; spi(0); h.st = 5; break;
	case 5: h.lba |= dout_ << 16; t->hps_enable = 0; h.wait = 4 + rnd(200); h.st = 6;
		if (verbose) printf("%10.3f ms %s disk %d block %u, %d\n", tk / 40e3, h.op == 2 ? "write" : "read", h.disk, h.lba, h.blks);
		nreq += h.op == 2; nrdreq += h.op == 1; if (h.op == 2) { nblk += h.blks; maxblk = std::max<long>(maxblk, h.blks); }
		if (((size_t)h.lba + h.blks) * 512 > img[h.disk].size()) BAD("request for disk %d block %u, %d blocks", h.disk, h.lba, h.blks);
		if (h.op == 1 && h.blks != 1) BAD("a read of %d blocks", h.blks);
		break;
	case 6: t->hps_enable = 1; h.wait = 3; h.st = 7; break;
	case 7: spi((h.op == 2 ? 0x18 : 0x17) | h.disk << 8); h.i = 0; h.n = h.blks * 512; h.buf.assign(h.n, 0); h.st = 8; break;
	case 8:
		if (h.op == 2 && h.i > 0) h.buf[h.i - 1] = dout_;
		if (h.i == h.n) {
			if (h.op == 2) for (int i = 0; i < h.n; i++) { size_t o = (size_t)h.lba * 512 + i; if (o < img[h.disk].size()) img[h.disk][o] = h.buf[i]; }
			t->hps_enable = 0; h.wait = 5 + (h.op == 2 && sdmax ? (rnd(6) ? rnd(sdmax) : rnd(sdmax * 5)) : 0); h.st = 0; break;
		}
		spi(h.op == 1 ? ((size_t)h.lba * 512 + h.i < img[h.disk].size() ? img[h.disk][(size_t)h.lba * 512 + h.i] : 0) : 0); h.i++;
		break;
	}
}
static void h_away(int n) { while (h.st != 0) { hps(); t->ce = (tk & 3) == 3; t->clk = 0; t->eval(); t->clk = 1; t->eval(); tk++; } h.wait = n; }
static void tick() { hps(); t->ce = (tk & 3) == 3; t->clk = 0; t->eval(); t->clk = 1; t->eval(); tk++; }
static void wait_ce(int n) { while (n--) for (int i = 0; i < 4; i++) tick(); }

// ------------------------------------------------ the initiator
static int slow;						// ACK delays, in ce
static bool until(int req) { for (int i = 0; i < 40000000; i++) { if (t->req == req) return true; tick(); } BAD("the target hangs, REQ %d", t->req); printf("FAIL\n"); exit(1); }
static void dly() { if (slow) wait_ce(rnd(slow)); else for (uint32_t i = rnd(5); i; i--) tick(); }
static void ackb() { t->ack = 1; until(0); dly(); t->ack = 0; }
static void outb(int v) { until(1); if (t->io) BAD("wrong direction"); t->din = v; dly(); ackb(); }
static int inb() { until(1); if (!t->io) BAD("wrong direction"); int v = t->dout; dly(); ackb(); return v; }
static void bus_reset() { t->rst = 1; wait_ce(2 + rnd(40)); t->ack = 0; t->rst = 0; wait_ce(1 + rnd(3)); }
static void select(int id) {
	for (int i = 0; i < 4000 && t->bsy; i++) tick();
	if (t->bsy) BAD("the bus stays busy");
	t->din = 1 << id; t->sel = 1; for (int i = 0; i < 4000 && !t->bsy; i++) tick();
	if (!t->bsy) { BAD("ID %d does not answer", id); }
	wait_ce(1); t->sel = 0;
}
static void cdb(int op, uint32_t lba, int n) {
	bool ten = mode != SASI && (n > 255 ? n != 256 : rnd(2));
	if (ten) { outb(op | 0x20); outb(0); outb(lba >> 24); outb(lba >> 16); outb(lba >> 8); outb(lba); outb(0); outb(n >> 8); outb(n); outb(0); }
	else { outb(op); outb(lba >> 16); outb(lba >> 8); outb(lba); outb(n); outb(0); }
}
static void status() { int s = inb(), m = inb(); if (s || m) BAD("status %02x, message %02x", s, m); until(0); }
static void cmp_img(int id, uint32_t lba, int n, const char *w) {
	int s = slot(id); checks++;
	for (int i = 0; i < n; i++) if (!std::equal(ref[s].begin() + (lba + i) * bs, ref[s].begin() + (lba + i + 1) * bs, img[s].begin() + (lba + i) * bs))
	{
		int c = 0, f = -1; for (int j = 0; j < bs; j++) if (ref[s][(lba + i) * bs + j] != img[s][(lba + i) * bs + j]) { c++; if (f < 0) f = j; }
		BAD("ID %d sector %u is not what was written, %s (%d bytes, first %d)", id, lba + i, w, c, f);
	}
}
static bool strict;						// the image must hold the data at the status already
static void quiet() { for (int i = 0; i < 400; i++) { tick(); if (t->pending) i = 0; } }
static void rd(int id, uint32_t lba, int n) {
	select(id); cdb(8, lba, n); int s = slot(id); checks++;
	for (int i = 0; i < n; i++) {
		int c = 0, f = -1; for (int j = 0; j < bs; j++) if (inb() != ref[s][(lba + i) * bs + j]) { c++; if (f < 0) f = j; }
		if (c) BAD("ID %d sector %u read back wrong (%d of %d; %d bytes, first %d)", id, lba + i, i, n, c, f);
	}
	status();
}
static void wr(int id, uint32_t lba, int n, int stop = -1, int how = 0) {
	select(id); cdb(10, lba, n); int s = slot(id);
	std::vector<uint8_t> d(n * bs); uint32_t k = rnd(); for (auto &x : d) { k = k * 1103515245 + 12345; x = k >> 16; }
	for (int i = 0; i < n * bs; i++) {
		if (i == stop) {						// a bus reset in the middle
			until(1); int full = i / bs;
			std::copy(d.begin(), d.begin() + full * bs, ref[s].begin() + lba * bs);
			if (how && i % bs == 511) {			// with the ACK of a sector's last byte: it may count or not
				t->din = d[i]; t->ack = 1; wait_ce(rnd(5)); bus_reset(); quiet();
				uint32_t o = (lba + full) * bs;
				if (std::equal(d.begin() + full * bs, d.begin() + full * bs + bs, img[s].begin() + o)) std::copy(d.begin() + full * bs, d.begin() + full * bs + bs, ref[s].begin() + o);
			} else bus_reset();
			return;
		}
		outb(d[i]);
	}
	std::copy(d.begin(), d.end(), ref[s].begin() + lba * bs);
	until(1); if (strict) cmp_img(id, lba, n, "at its status");
	status();
}

// the floppies in the XDF mode: a sector byte by byte, as the floppy controller asks for it
static void fpos(int unit, int b) { t->f_unit = 1 << unit; t->f_track = b / 30; t->f_head = b / 15 & 1; t->f_sect = b % 15; }
static void fwait() { tick(); t->f_rd = t->f_wr = t->f_sync = 0; for (int i = 0; i < 4; i++) tick(); for (int i = 0; t->f_busy; i++) { tick(); if (i > 40000000) { BAD("the floppy hangs"); printf("FAIL\n"); exit(1); } } tick(); tick(); }
static void fsync_(int unit) { fpos(unit, 0); t->f_sync = 1; fwait(); }
static void frd(int unit, int b) {
	bool ok = true; fpos(unit, b); checks++;
	for (int i = 0; i < 512; i++) { t->f_addr = i; t->f_rd = 1; fwait(); ok &= t->f_rdat == ref[unit][b * 512 + i]; }
	if (!ok) BAD("floppy %d sector %d read back wrong", unit, b);
}
static void fwr(int unit, int b) {
	fpos(unit, b); for (int i = 0; i < 512; i++) { uint8_t v = rnd(); t->f_addr = i; t->f_wdat = v; t->f_wr = 1; fwait(); ref[unit][b * 512 + i] = v; }
	if (rnd(4)) fsync_(unit);
}
static void fcmp(const char *w) {
	for (int u = 0; u < 2; u++) fsync_(u);
	quiet(); checks++; for (int u = 0; u < 2; u++) for (int b = 0; b < FB; b++) if (!std::equal(ref[u].begin() + b * 512, ref[u].begin() + b * 512 + 512, img[u].begin() + b * 512)) BAD("floppy %d sector %d is not what was written, %s", u, b, w);
}
static bool rest;							// wait after each command
int main(int argc, char **argv) {
	setvbuf(stdout, 0, _IOLBF, 0); verbose = getenv("V");
	int N = argc > 1 ? atoi(argv[1]) : 300; rs += argc > 2 ? strtoull(argv[2], 0, 0) * 0x9E3779B97F4A7C15ull : 0;
	mode = argc > 3 ? atoi(argv[3]) : WB; rest = argc > 4; strict = mode == WB; bool aborts = strict; bool fd = mode == XDF;
	if (mode == SASI) { bs = 256; NS = NB * 2; }
	if (mode == SASI || fd) IDS = {0};		// (SASI: ID 0 alone is the SASI disk; XDF mode: IDs 2-5 get no answer from the MiSTer)
	t = new Vtop; for (int s = 0; s < 8; s++) { img[s].resize(s < 2 ? (fd ? FB * 512 : 0) : NB * 512); for (auto &x : img[s]) x = rnd(); ref[s] = img[s]; }
	t->size = NB * 512; t->fdsize = fd ? FB * 512 : 0; for (int i = 0; i < 40; i++) tick(); t->rstn = 1; wait_ce(10); t->mounted = fd ? 0x07 : 0xf4; wait_ce(10); t->mounted = 0; wait_ce(6000);
	// a block read, then written; written twice; the two halves of an SD block (SASI) by themselves
	for (int id : IDS) { rd(id, 7, 1); wr(id, 7, 1); quiet(); cmp_img(id, 7, 1, "after a read of the same sector"); rd(id, 7, 1); }
	for (int id : IDS) { wr(id, 9, 1); quiet(); wr(id, 9, 1); quiet(); cmp_img(id, 9, 1, "after an earlier write of it"); }
	for (int id : IDS) { wr(id, 20, 1); quiet(); wr(id, 21, 1); quiet(); cmp_img(id, 20, 2, "one by one"); }
	if (fd) { for (int u = 0; u < 2; u++) { frd(u, 33); fwr(u, 33); } fcmp("after a read of it"); for (int u = 0; u < 2; u++) { fwr(u, 40); fsync_(u); fwr(u, 40); } fcmp("after an earlier write of it"); }
	// broken off, and at once another write to the same places while the MiSTer is away
	if (aborts) for (int i = 0; i < 24; i++) {
		int id = IDS[rnd(IDS.size())], h = 8 * (4 + rnd(8)), a = rnd(4), n = 2 + rnd(3);
		sdmax = 0; wr(id, 200, 1); h_away(10000 + rnd(60000));
		wr(id, h + a, 8, n * 512 + rnd(512)); wr(id, h + rnd(3) + (rnd(3) ? 0 : 16), 1 + rnd(6)); if (rnd(2)) rd(id, h, 8); quiet(); cmp_img(id, 0, NS, "written twice in a row");
	}
	sdmax = 4000;
	if (!N) { printf("%ld wrong in the first tests\n", fails); return 0; }
	// speed: 64 sectors in one command, the SD card away 3.5 ms at each write
	{ int o = sdmax; sdmax = 0; long r0 = nreq, q0 = nrdreq; uint64_t t0 = tk; wr(0, 65, 64 * 512 / bs); quiet(); printf("64 sectors: %ld writes, %ld reads asked for, %.2f ms without the SD card\n", nreq - r0, nrdreq - q0, (tk - t0) / 40e3); sdmax = o; }
	uint32_t base = 0; int nab = 0, nw = 0, nr = 0;
	for (int i = 0; i < N; i++) {
		if (rnd(8) == 0) base = rnd(NS - 80);
		slow = rnd(6) ? 0 : 1 + rnd(12); sdmax = rnd(4) ? 3000 : rnd(4) ? 0 : 30000;
		int id = IDS[rnd(3) ? rnd(std::min<int>(2, IDS.size())) : rnd(IDS.size())]; int n = rnd(60) ? 1 + rnd(rnd(3) ? 10 : 30) : 1 + rnd(mode == SASI ? 255 : 256 + 20); static uint32_t last; uint32_t lba = std::min<uint32_t>(rnd(4) ? base + rnd(24) : last, NS - n);
		if (n > 60) slow = 0;
		last = rnd(2) ? lba : lba + n - 1; int k = rnd(100);
		if (k < 38) { rd(id, lba, n); nr++; }
		else if (k < 85 || !aborts) { wr(id, lba, n); nw++; }
		else { int e = rnd(3); int st = e == 0 ? rnd(n * bs) : e == 1 ? rnd(n) * bs : rnd(n) * bs + bs - 1; wr(id, lba, n, st, rnd(2)); nab++; if (rnd(2)) rd(rnd(3) ? id : IDS[rnd(IDS.size())], lba, 1 + rnd(std::min<int>(8, NS - lba))); }
		if (rest) quiet();
		if (fd) for (int q = rnd(4); q; q--) { static int fb; if (rnd(4) == 0) fb = rnd(FB - 8); int u = rnd(2), b = fb + rnd(3); if (rnd(2)) frd(u, b); else fwr(u, b); }
		if (rnd(12) == 0) { if (fd) fcmp("after a rest"); quiet(); for (int d : IDS) cmp_img(d, 0, NS, "after a rest"); }
		if (fails > maxbad) break;
	}
	if (fd) fcmp("at the end");
	quiet(); for (int d : IDS) cmp_img(d, 0, NS, "at the end");
	printf("%d reads, %d writes, %d writes broken off; %ld requests for %ld blocks (at most %ld); %ld checks, %ld wrong, %.2f s\n", nr, nw, nab, nreq, nblk, maxblk, checks, fails, tk / 40e6);
	printf("%s\n", fails ? "FAIL" : "PASS"); return fails != 0;
}
