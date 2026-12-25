// ap030_alu_lean against ap030_alu: every operation, size and flag input with
// random and edge operands; ROXL and ROXR repeated as S_GEN_EXEC does.
#include "Valutb.h"
#include "verilated.h"
#include <cstdio>
#include <random>
int main() {
	Valutb t; std::mt19937 r(5); long n = 0, bad = 0;
	const uint32_t edge[] = {0, 1, 0x7f, 0x80, 0xff, 0x7fff, 0x8000, 0xffff, 0x7fffffff, 0x80000000, 0xffffffff, 0x100, 0x10000};
	for (int op = 0; op < 40; op++) for (int sz = 0; sz < 3; sz++) for (int f = 0; f < 32; f++) for (int k = 0; k < 3000; k++) {
		uint32_t a = k & 1 ? r() : edge[r() % 13], b = k & 2 ? r() : edge[r() % 13]; int c = k < 256 ? k & 63 : r() & 63;
		t.op = op; t.size = sz; t.fin = f; t.a = a; t.b = b; t.cnt = c; t.eval(); n++;
		uint32_t want = t.r0; int wf = t.f0;
		if (op == 27 || op == 28) {
			uint32_t d = b, mk = sz == 0 ? 0xff : sz == 1 ? 0xffff : 0xffffffff;
			for (int m = c;; m--) { t.b = d; t.cnt = m; t.eval(); t.fin = t.f1; d = (d & ~mk) | (t.r1 & mk); if (m <= 1) break; }
		}
		if (t.r1 != want || t.f1 != wf) { if (bad++ < 8) printf("op %d size %d count %d a %08x b %08x flags %x: %08x/%x, not %08x/%x\n", op, sz, c, a, b, f, t.r1, t.f1, want, wf); }
	}
	printf("%ld cases, %ld differ: %s\n", n, bad, bad ? "FAIL" : "PASS"); return bad != 0;
}
