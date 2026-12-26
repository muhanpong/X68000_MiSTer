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
static const int NS = 512;				// sectors a disk
static const int IDS[5] = {0, 2, 3, 4, 5};
static int slot(int id) { return id ? id + 2 : 2; }
static std::vector<uint8_t> img[8], ref[8];
static int sdmax = 4000, only = 0; static long nreq, nblk, nrdreq, maxblk;
static int maxbad = 12;
#define BAD(...) do { if (++fails <= maxbad) { printf("%10.3f ms WRONG: ", tk / 40e3); printf(__VA_ARGS__); printf("\n"); } } while (0)

// ------------------------------------------------ the MiSTer program
static struct { int st, wait, n, i, op, disk, blks; uint32_t lba; std::vector<uint8_t> buf; bool strobe; } h;
static bool hps_idle() { return h.st == 0; }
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
		nreq += h.op == 2; nrdreq += h.op == 1; if (h.op == 2) { nblk += h.blks; maxblk = std::max<long>(maxblk, h.blks); }
		if (h.lba + h.blks > NS) BAD("request for disk %d block %u, %d blocks", h.disk, h.lba, h.blks);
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
	bool ten = n > 255 ? n != 256 : rnd(2);
	if (ten) { outb(op | 0x20); outb(0); outb(lba >> 24); outb(lba >> 16); outb(lba >> 8); outb(lba); outb(0); outb(n >> 8); outb(n); outb(0); }
	else { outb(op); outb(lba >> 16); outb(lba >> 8); outb(lba); outb(n); outb(0); }
}
static void status() { int s = inb(), m = inb(); if (s || m) BAD("status %02x, message %02x", s, m); until(0); }
static void cmp_img(int id, uint32_t lba, int n, const char *w) {
	int s = slot(id); checks++;
	for (int i = 0; i < n; i++) if (!std::equal(ref[s].begin() + (lba + i) * 512, ref[s].begin() + (lba + i + 1) * 512, img[s].begin() + (lba + i) * 512))
		BAD("ID %d sector %u is not what was written, %s", id, lba + i, w);
}
static bool strict;						// the image must hold the data at the status already
static void quiet() { wait_ce(50); do tick(); while (!hps_idle()); wait_ce(60); do tick(); while (!hps_idle()); }
static void rd(int id, uint32_t lba, int n) {
	select(id); cdb(8, lba, n); int s = slot(id); checks++;
	for (int i = 0; i < n; i++) { bool ok = true; for (int j = 0; j < 512; j++) ok &= inb() == ref[s][(lba + i) * 512 + j]; if (!ok) BAD("ID %d sector %u read back wrong (%d of %d)", id, lba + i, i, n); }
	status();
}
static void wr(int id, uint32_t lba, int n, int stop = -1, int how = 0) {
	select(id); cdb(10, lba, n); int s = slot(id);
	std::vector<uint8_t> d(n * 512); uint32_t k = rnd(); for (auto &x : d) { k = k * 1103515245 + 12345; x = k >> 16; }
	for (int i = 0; i < n * 512; i++) {
		if (i == stop) {						// a bus reset in the middle
			until(1); int full = i / 512;
			std::copy(d.begin(), d.begin() + full * 512, ref[s].begin() + lba * 512);
			if (how && i % 512 == 511) {			// with the ACK of a sector's last byte: it may count or not
				t->din = d[i]; t->ack = 1; wait_ce(rnd(5)); bus_reset(); quiet();
				uint32_t o = (lba + full) * 512;
				if (std::equal(d.begin() + full * 512, d.begin() + full * 512 + 512, img[s].begin() + o)) std::copy(d.begin() + full * 512, d.begin() + full * 512 + 512, ref[s].begin() + o);
			} else bus_reset();
			return;
		}
		outb(d[i]);
	}
	std::copy(d.begin(), d.end(), ref[s].begin() + lba * 512);
	until(1); if (strict) cmp_img(id, lba, n, "at its status");
	status();
}
int main(int argc, char **argv) {
	setvbuf(stdout, 0, _IOLBF, 0);
	int N = argc > 1 ? atoi(argv[1]) : 300; rs += argc > 2 ? strtoull(argv[2], 0, 0) * 0x9E3779B97F4A7C15ull : 0;
	int wbuf = argc > 3 ? atoi(argv[3]) : 1; strict = wbuf; bool aborts = wbuf;
	t = new Vtop; for (int s = 2; s < 8; s++) { img[s].resize(NS * 512); for (auto &x : img[s]) x = rnd(); ref[s] = img[s]; }
	t->size = NS * 512; for (int i = 0; i < 40; i++) tick(); t->rstn = 1; wait_ce(10); t->mounted = 0xf4; wait_ce(10); t->mounted = 0; wait_ce(10);
	// one sector read, then written
	for (int id : IDS) { rd(id, 7, 1); wr(id, 7, 1); quiet(); cmp_img(id, 7, 1, "after a read of the same sector"); }
	// ... written twice
	for (int id : IDS) { wr(id, 9, 1); quiet(); wr(id, 9, 1); quiet(); cmp_img(id, 9, 1, "after an earlier write of it"); }
	if (!wbuf) { printf("%ld wrong\n", fails); printf("%s\n", fails ? "SEEN" : "NOT SEEN"); for (int s = 2; s < 8; s++) ref[s] = img[s]; fails = 0; }
	// speed: 64 sectors in one command, the SD card away 3.5 ms at each write
	{ int o = sdmax; sdmax = 0; long r0 = nreq, q0 = nrdreq; uint64_t t0 = tk; wr(0, 65, 64); quiet(); printf("64 sectors: %ld writes, %ld reads asked for, %.2f ms without the SD card\n", nreq - r0, nrdreq - q0, (tk - t0) / 40e3); sdmax = o; }
	uint32_t base = 0; int nab = 0, nw = 0, nr = 0;
	for (int i = 0; i < N; i++) {
		if (rnd(8) == 0) base = rnd(NS - 80);
		slow = rnd(6) ? 0 : 1 + rnd(12); sdmax = rnd(4) ? 3000 : rnd(4) ? 0 : 30000;
		int id = rnd(3) ? IDS[rnd(2)] : IDS[rnd(5)]; int n = rnd(60) ? 1 + rnd(rnd(3) ? 10 : 30) : 1 + rnd(256 + 20); uint32_t lba = std::min<uint32_t>(base + rnd(24), NS - n);
		if (n > 60) slow = 0;
		int k = rnd(100);
		if (k < 38) { rd(id, lba, n); nr++; }
		else if (k < 85 || !aborts) { wr(id, lba, n); nw++; }
		else { int e = rnd(3); int st = e == 0 ? rnd(n * 512) : e == 1 ? rnd(n) * 512 : rnd(n) * 512 + 511; wr(id, lba, n, st, rnd(2)); nab++; if (rnd(2)) rd(rnd(3) ? id : IDS[rnd(5)], lba, 1 + rnd(std::min<int>(8, NS - lba))); }
		if (rnd(12) == 0) { quiet(); for (int d : IDS) cmp_img(d, 0, NS, "after a rest"); }
		if (fails > maxbad) break;
	}
	quiet(); for (int d : IDS) cmp_img(d, 0, NS, "at the end");
	printf("%d reads, %d writes, %d writes broken off; %ld requests for %ld blocks (at most %ld); %ld checks, %ld wrong, %.2f s\n", nr, nw, nab, nreq, nblk, maxblk, checks, fails, tk / 40e6);
	printf("%s\n", fails ? "FAIL" : "PASS"); return fails != 0;
}
