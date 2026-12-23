// SPDX-License-Identifier: GPL-3.0-or-later
// The sprite layer with spr_y_reg 1 against 0 (and a copy whose line number is
// one clock later still, which has to differ): random sprites, patterns,
// backgrounds, video modes, line lengths and register writes at any time.
// args: seed lines
#include "Vtop.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstdint>
static uint64_t s; static uint32_t rnd() { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s >> 16; }
static uint32_t R(uint32_t n) { return rnd() % n; }
int main(int c, char** v) {
	s = 0x9E3779B97F4A7C15ull * (atoi(v[1]) + 1); long lines = atol(v[2]);
	auto* t = new Vtop; uint64_t clk = 0, dots = 0, diff = 0, bad = 0; bool cmp = false;
	auto tick = [&] {
		t->clk = 0; t->eval(); t->clk = 1; t->eval(); clk++;
		if (!cmp) return;
		dots += t->dot_ref != 0; bad += t->dot_bad != t->dot_ref;
		if (t->dot_new != t->dot_ref && diff++ < 5) printf("clock %lu: %02x, %02x expected\n", (unsigned long)clk, t->dot_new, t->dot_ref);
	};
	auto wr = [&](uint32_t a, uint16_t d) { t->addr = a; t->wdat = d; t->wr = 1; };
	auto put = [&](uint32_t a, uint16_t d) { wr(a, d); tick(); t->wr = 0; };
	t->rstn = 0; for (int i = 0; i < 8; i++) tick(); t->rstn = 1;
	for (uint32_t a = 0xEB8000; a < 0xEC0000; a += 2) put(a, R(4) ? rnd() : 0);
	for (uint32_t a = 0xEB0000; a < 0xEB0400; a += 2) put(a, 0);
	auto mode = [&] {
		static const uint8_t hb[] = {0x04, 0x09, 0x0D, 0x1B};
		t->hres = R(4); t->vres = R(2); t->vd1 = R(2); t->hfreq = R(2); t->field = R(2);
		t->hvbgn = hb[R(4)]; t->hvend = t->hvbgn + (32 << R(2)); t->vvbgn = 0x10 + R(0x30); t->vvend = t->vvbgn + 256;
	};
	auto one = [&](uint32_t line) { // a register write
		switch (R(12)) {
		case 0: case 1: wr(0xEB080E, R(8) ? 0x10 + R(0x30) : R(256)); break; // vertical display start
		case 2: wr(0xEB0800 + 2 * R(4), rnd()); break;                       // scroll
		case 3: if (!R(6)) wr(0xEB0808, R(0x40) | (R(8) ? 0x209 : 0)); break;
		case 4: if (!R(8)) wr(0xEB0810, R(32)); break;
		case 5: if (!R(4)) wr(0xEB080C, R(64)); break;
		default: { uint32_t n = R(128) * 8; switch (R(4)) {
			case 0: wr(0xEB0000 + n, R(0x220)); break;
			case 1: wr(0xEB0002 + n, (line + R(80)) & 0x3FF); break;
			case 2: wr(0xEB0004 + n, rnd()); break;
			default: wr(0xEB0006 + n, R(4)); } }
		}
	};
	mode(); put(0xEB0808, 0x209);
	int left = 0; long done = 0;
	for (long l = 0; l < lines + 200; l++) {
		cmp = l >= 200; // both line buffers have been written by then
		bool first = left == 0; if (first) left = 20 + R(90);
		left--;
		t->hcomp = 1; t->vpstart = first; t->vblank = left < 4; if (first) mode();
		tick(); t->hcomp = 0; t->vpstart = 0;
		uint32_t off = t->line_ref;
		int len = R(3) ? 2400 + R(300) : 4800 + R(500);
		for (int i = 1; i < len; i++) {
			t->wr = 0; if (!R(24)) one(off);
			tick();
		}
		done += cmp;
	}
	printf("%ld lines, %lu dots drawn, %lu differ; a clock later still: %lu differ\n", done, (unsigned long)dots, (unsigned long)diff, (unsigned long)bad);
	puts(!diff && bad && dots > 1000 ? "PASS" : "FAIL");
}
