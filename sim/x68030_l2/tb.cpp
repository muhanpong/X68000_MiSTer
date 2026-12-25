// x68030_l2 against a reference memory: random reads, bursts and writes of a
// processor at each clock enable pattern, a bridge with random delays below,
// and other bus masters that write main RAM (inv_a, inv_b).
#include "Vx68030_l2.h"
#include "verilated.h"
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <deque>
#include <map>
#include <utility>
static uint64_t seed = 1;
static uint32_t rnd() { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return seed >> 16; }
static std::map<uint32_t, uint32_t> mem, gold;            // longword address: below the cache; as the program sees it
static std::map<uint32_t, std::deque<std::pair<uint64_t, uint32_t>>> past;   // values another master replaced, and when
static uint32_t init(uint32_t a) { return a * 0x9E3779B1u ^ 0x5A5A1234u; }
static uint32_t rd(std::map<uint32_t, uint32_t> &m, uint32_t a) { auto i = m.find(a); return i == m.end() ? init(a) : i->second; }
static uint32_t merge(uint32_t o, uint32_t n, int be) { for (int b = 0; b < 4; b++) if (be >> b & 1) { uint32_t k = 0xFFu << 8 * b; o = (o & ~k) | (n & k); } return o; }
static uint32_t addr() {                                  // longword address: few lines, many tags, some ROM, some above 16 MB
	uint32_t line = rnd() % 6 * 0x155 & 0x3FF, tag = rnd() % 5 == 0 ? 0x3C0 | (rnd() & 3) : (rnd() % 4 * 0xBB) & 0x2FF;
	if (rnd() % 3 == 0) tag = (tag & ~0x300u) | (rnd() & 3) << 8 | (1 + rnd() % 7) << 10;
	return tag << 12 | line << 2 | (rnd() & 3);
}
static bool rom(uint32_t x) { return (x >> 20) == 3; }
int main(int argc, char **argv) {
	int speed = argc > 1 ? atoi(argv[1]) : 3; long want = argc > 2 ? atol(argv[2]) : 300000; seed = argc > 3 ? atol(argv[3]) : 12345;
	const unsigned every = argc > 4 ? atoi(argv[4]) : 12;     // another master's write: one free clock in this many
	Vx68030_l2 *t = new Vx68030_l2; uint64_t T = 0; long done = 0, hits = 0, reads = 0, writes = 0, drops = 0, raced = 0, bad = 0;
	// processor
	bool act = false, rw = false, burst = false; uint32_t a = 0; int beats = 0; uint64_t taken = 0; bool below = false;
	// bridge
	int ds = 0, dn = 0, wait = 0; uint32_t da = 0, dd = 0; int dbe = 0; bool drw = false;
	bool ia = false, ib = false; uint32_t iaa = 0;
	t->reset_n = 0; t->u_req = 0;
	std::deque<uint32_t> wq; auto queued = [&](uint32_t x) { for (auto y : wq) if (y == x) return true; return false; };   // writes answered, not yet in memory
	auto edge = [&] { t->clk = 0; t->eval(); t->clk = 1; t->eval(); T++; };
	for (int i = 0; i < 4; i++) edge();
	t->reset_n = 1;
	while (done < want && bad < 5 && T < (uint64_t)want * 400) {
		static const uint8_t pat[4] = {0x88, 0xAA, 0x5B, 0xFF};
		t->clk = 0; t->cpu_ce = pat[speed] >> (T & 7) & 1;
		if (T % 1000000 == 999999) {                      // a reset now and then: requests in flight are gone
			t->reset_n = 0; t->u_req = 0; act = false; ds = 0; t->d_valid = 0; t->d_last = 0; ia = ib = false;
			gold = mem; past.clear(); wq.clear();
		}
		// a new request, held until taken
		if (!act && !t->u_req && rnd() % 3) {
			a = addr(); rw = rnd() % 4 != 0; if (rom(a)) rw = true; burst = rw && rnd() % 3;
			t->u_req = 1; t->u_rw = rw; t->u_burst = burst; t->u_addr = a << 2 | (rnd() & 3);
			t->u_be = rw ? 15 : 1 + rnd() % 15; t->u_wdata = rnd() ^ rnd() << 16;
		}
		// another master writes while the bridge is free
		t->inv_a = ia; t->inv_b = ib; t->inv_a_addr = t->inv_b_addr = iaa >> 2; ia = ib = false;
		if (ds == 0 && rnd() % every == 0) {
			uint32_t x = addr(); bool pend = !t->u_req && act && !rw && x == a;
			if (!rom(x) && !pend && !(t->d_req && !t->d_rw && t->d_addr >> 2 == x) && !queued(x)) {
				uint32_t v = rnd() ^ rnd() << 16; auto &h = past[x]; h.push_back({T, rd(gold, x)}); if (h.size() > 64) h.pop_front(); gold[x] = mem[x] = v;
				iaa = x; (rnd() & 1 ? ia : ib) = true; drops++;
			}
		}
		// the bridge's answers
		t->d_ready = ds == 1; 
		t->eval();
		bool dt = t->d_req && t->d_ready && t->d_ce, utake = t->u_req && t->u_ready && t->cpu_ce, resp = act && t->u_valid && t->cpu_ce;
		bool dbeat = t->d_valid && t->d_ce;
		uint32_t rv = t->u_rdata; int rwd = t->u_word; bool rl = t->u_last;
		uint32_t qa = t->d_addr >> 2, qd = t->d_wdata; int qbe = t->d_be; bool qrw = t->d_rw, qb = t->d_burst, dreq = t->d_req;
		t->clk = 1; t->eval(); T++;
		t->reset_n = 1;
		if (dbeat) { t->d_valid = 0; t->d_last = 0; if (ds == 3) ds = 0; else if (ds == 4) { ds = 2; wait = 1 + rnd() % 4; } }
		if (ds == 0 && dreq && rnd() % 3 == 0) ds = 1;
		else if (dt) { da = qa; dd = qd; dbe = qbe; drw = qrw; dn = qrw && qb ? 4 : 1; ds = 2; wait = rnd() % 12; if (qrw) below = true; }
		else if (ds == 2 && wait-- <= 0) {
			if (!drw) { mem[da] = merge(rd(mem, da), dd, dbe); if (wq.empty() || wq.front() != da) { printf("clock %llu: write %06x out of order\n", (unsigned long long)T, da << 2); bad++; } else wq.pop_front(); }
			t->d_valid = 1; t->d_word = da & 3; t->d_rdata = drw ? rd(mem, da) : 0xDEADBEEF; dn--;
			t->d_last = dn == 0; da = (da & ~3u) | ((da + 1) & 3); ds = dn ? 4 : 3;
		}
		if (utake) {
			t->u_req = 0; act = true; taken = T; beats = 0; below = false;
			if (!rw) { gold[a] = merge(rd(gold, a), t->u_wdata, t->u_be); writes++; wq.push_back(a); } else reads++;
		} else if (resp) {
			uint32_t x = (a & ~3u) | ((a + beats) & 3);
			if (rw) {
				uint32_t g = rd(gold, x); bool old = false;       // or what it held at some time since the request
				for (auto &e : past[x]) old |= e.first + 3 >= taken && e.second == rv;
				if (rv != g && old) raced++;
				if ((rv != g && !old) || rwd != (int)(x & 3)) { printf("clock %llu: %06x word %d is %08x, not %08x word %d\n", (unsigned long long)T, x << 2, rwd, rv, g, x & 3); bad++; }
			}
			beats++;
			if (rl != (!burst || beats == 4)) { printf("clock %llu: last %d at beat %d\n", (unsigned long long)T, rl, beats); bad++; }
			if (rl) { act = false; done++; if (rw && !below) hits++; }
		}
	}
	printf("speed %d: %ld requests (%ld reads, %ld answered by the cache, %ld writes, %ld lines dropped, %ld reads raced one), %llu clocks: %s\n", speed, done, reads, hits, writes, drops, raced,
	       (unsigned long long)T, bad || done < want ? "FAIL" : "PASS");
	return bad || done < want;
}
