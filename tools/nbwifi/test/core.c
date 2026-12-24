/* SPDX-License-Identifier: GPL-2.0-or-later
 * The core's side of NetBridge's shared area (docs/PROTOCOL.md there), with a
 * TAP interface in place of the emulated network card.  usage: core FILE TAP */
#include <fcntl.h>
#include <linux/if_tun.h>
#include <net/if.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>
int main(int c, char **v) {
	static const uint8_t mac[6] = { 0x02, 0x4E, 0x45, 0x58, 0x33, 0x01 };
	struct ifreq r;
	uint8_t b[2048], beat = 0;
	int f = open(v[1], O_RDWR), t = open("/dev/net/tun", O_RDWR | O_NONBLOCK), n;
	volatile uint8_t *m = mmap(0, 0x3000, PROT_READ | PROT_WRITE, MAP_SHARED, f, 0);
	(void)c;
	memset(&r, 0, sizeof r); strcpy(r.ifr_name, v[2]); r.ifr_flags = IFF_TAP | IFF_NO_PI;
	if (m == MAP_FAILED || ioctl(t, TUNSETIFF, &r) < 0) { perror("core"); return 1; }
	for (n = 0; n < 6; n++) m[0x10 + n] = mac[n];
	m[0x16] = 0x31; memcpy((void *)(m + 0x18), "MiSTNet", 7); m[1] = 2; m[7] = 1; m[0] = 0xE7;
	m[2] = m[8] + 1;                                    /* ask for a frame */
	for (;;) {
		struct pollfd p = { t, POLLIN, 0 };
		poll(&p, 1, 1);
		m[0x1F] = ++beat;
		if (m[8] == m[2]) {                             /* one has come */
			int len = m[0x1000] | (m[0x1001] & 7) << 8;
			for (n = 0; n < len; n++) b[n] = m[0x1002 + n];
			if (write(t, b, len - 4) < 0) {}
			m[2]++;
		}
		if (m[9] == m[4] && (n = read(t, b, sizeof b)) > 0) {
			for (int i = 0; i < n; i++) m[0x800 + i] = b[i];
			m[5] = n; m[6] = n >> 8; __sync_synchronize(); m[4]++;
		}
	}
}
