/* SPDX-License-Identifier: GPL-2.0-or-later
 *
 * nbwifi: MiSTer NetBridge over Wi-Fi.
 *
 * NetBridge (https://github.com/jnngill/MiSTer_NetBridge) puts the guest's
 * Ethernet frames on the MiSTer's network port as they are, from the guest's
 * own MAC address.  An access point drops frames from a MAC that has not
 * joined it, so that works on the cable only, and the MiSTer kernel has
 * neither a bridge nor NAT.  It does have TUN/TAP and IPv4 forwarding, and
 * that is enough:
 *
 *   core -- netbridge -- nbwifi (TAP) -- this program -- nbguest (TUN)
 *        -- the kernel's IPv4 forwarding -- wlan0
 *
 * The guest gets an address of the Wi-Fi network.  On the guest's side this
 * program answers every ARP request and is the DHCP server; on the network's
 * side the kernel answers ARP for the guest's address (a proxy ARP entry), so
 * both sides send to the MiSTer, which passes the packets on.  To the other
 * machines the guest looks like one more machine with the MiSTer's MAC.
 * IPv4 unicast only: no IPv6, no broadcasts or multicasts across.
 *
 * usage: nbwifi [-v] [-g GUEST_IP] [-i INTERFACE]
 *   -g  the guest's address (default: a free one near the end of the network)
 *   -i  the network interface (default: the one with the default route)
 *   -v  log what it does
 */
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/if_packet.h>
#include <linux/if_tun.h>
#include <net/if.h>
#include <net/if_arp.h>
#include <net/route.h>
#include <netinet/in.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

#define TAP_IF "nbwifi"
#define TUN_IF "nbguest"

typedef uint8_t u8;
static const u8 GWMAC[6] = { 0x02, 0x4E, 0x42, 0x57, 0x46, 0x01 };   /* ours, towards the guest */
static const u8 BCAST[6] = { 255, 255, 255, 255, 255, 255 };

static int ctl, tap, tun, verbose;
static volatile sig_atomic_t quit;
static u8 guest_mac[6], tap_mac[6];
static int have_mac;
static uint32_t want_ip;                    /* -g, network order as all addresses here */
static const char *want_if;

/* the network as it is now */
static struct net { char ifname[IFNAMSIZ]; uint32_t ip, mask, gw; } net;
static uint32_t guest_ip;                   /* 0: none yet */

static void on_sig(int s) { (void)s; quit = 1; }
static const char *ipstr(uint32_t ip) {
	static char b[4][16]; static int k;
	k = (k + 1) & 3;
	return inet_ntop(AF_INET, &ip, b[k], 16);
}
static void say(const char *what, uint32_t ip) {
	if (verbose) { fprintf(stderr, "nbwifi: %s %s\n", what, ip ? ipstr(ip) : ""); fflush(stderr); }
}
static uint16_t rd16(const u8 *p) { return p[0] << 8 | p[1]; }
static void wr16(u8 *p, unsigned v) { p[0] = v >> 8; p[1] = v; }
static uint32_t ip_at(const u8 *p) { uint32_t v; memcpy(&v, p, 4); return v; }

static long now_ms(void) {
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return t.tv_sec * 1000L + t.tv_nsec / 1000000L;
}

static int put_file(const char *path, const char *text) {
	int f = open(path, O_WRONLY), r;
	if (f < 0) return -1;
	r = write(f, text, strlen(text));
	close(f);
	return r;
}

static int open_if(const char *name, int kind) {
	struct ifreq r;
	char p[80];
	int f = open("/dev/net/tun", O_RDWR | O_NONBLOCK);
	if (f < 0) { perror("nbwifi: /dev/net/tun"); exit(1); }
	memset(&r, 0, sizeof r);
	r.ifr_flags = kind | IFF_NO_PI;
	strcpy(r.ifr_name, name);
	if (ioctl(f, TUNSETIFF, &r) < 0) { fprintf(stderr, "nbwifi: %s: %s\n", name, strerror(errno)); exit(1); }
	/* netbridge holds on to the interface: keep it when this program restarts */
	ioctl(f, TUNSETPERSIST, 1);
	snprintf(p, sizeof p, "/proc/sys/net/ipv6/conf/%s/disable_ipv6", name);
	put_file(p, "1");
	if (ioctl(ctl, SIOCGIFFLAGS, &r) == 0) {
		r.ifr_flags |= IFF_UP;
		if (ioctl(ctl, SIOCSIFFLAGS, &r) < 0) perror("nbwifi: interface up");
	}
	return f;
}

/* ---- the network's side ---- */

static uint32_t if_addr(const char *name, unsigned long req) {
	struct ifreq r;
	memset(&r, 0, sizeof r);
	snprintf(r.ifr_name, IFNAMSIZ, "%s", name);
	r.ifr_addr.sa_family = AF_INET;
	if (ioctl(ctl, req, &r) < 0) return 0;
	return ((struct sockaddr_in *)&r.ifr_addr)->sin_addr.s_addr;
}

/* the interface with the default route (the lowest metric), its address and gateway */
static struct net look(void) {
	struct net n;
	char line[256], name[64];
	unsigned dst, gw, flags, mask, best = ~0u, metric;
	FILE *f = fopen("/proc/net/route", "r");
	memset(&n, 0, sizeof n);
	while (f && fgets(line, sizeof line, f)) {
		if (sscanf(line, "%63s %x %x %x %*d %*d %u %x", name, &dst, &gw, &flags, &metric, &mask) != 6) continue;
		if (dst || mask || !(flags & RTF_GATEWAY) || !(flags & RTF_UP)) continue;
		if (want_if && strcmp(want_if, name)) continue;
		if (metric >= best) continue;
		best = metric;
		snprintf(n.ifname, IFNAMSIZ, "%.15s", name);
		n.gw = gw;
	}
	if (f) fclose(f);
	if (!n.ifname[0] && want_if) snprintf(n.ifname, IFNAMSIZ, "%s", want_if);
	if (n.ifname[0]) {
		n.ip = if_addr(n.ifname, SIOCGIFADDR);
		n.mask = if_addr(n.ifname, SIOCGIFNETMASK);
	}
	if (!n.ip) memset(&n, 0, sizeof n);
	return n;
}

static void route(unsigned long req, uint32_t ip) {
	struct rtentry r;
	memset(&r, 0, sizeof r);
	((struct sockaddr_in *)&r.rt_dst)->sin_family = AF_INET;
	((struct sockaddr_in *)&r.rt_dst)->sin_addr.s_addr = ip;
	((struct sockaddr_in *)&r.rt_genmask)->sin_family = AF_INET;
	((struct sockaddr_in *)&r.rt_genmask)->sin_addr.s_addr = 0xFFFFFFFFu;
	r.rt_flags = RTF_UP | RTF_HOST;
	r.rt_dev = (char *)TUN_IF;
	if (ioctl(ctl, req, &r) < 0 && req == SIOCADDRT && errno != EEXIST) perror("nbwifi: route");
}

static void proxy_arp(unsigned long req, uint32_t ip, const char *dev) {
	struct arpreq r;
	memset(&r, 0, sizeof r);
	r.arp_pa.sa_family = AF_INET;
	((struct sockaddr_in *)&r.arp_pa)->sin_addr.s_addr = ip;
	r.arp_ha.sa_family = ARPHRD_ETHER;
	r.arp_flags = ATF_PUBL;
	snprintf(r.arp_dev, sizeof r.arp_dev, "%s", dev);
	if (ioctl(ctl, req, &r) < 0 && req == SIOCSARP) perror("nbwifi: proxy ARP");
}

/* Tell the gateway where the guest is, as a machine of its own would by asking
 * for the gateway's address now and then.  Otherwise the gateway must ask once
 * its own entry has aged, by a broadcast, which Wi-Fi may lose, and until it
 * gets an answer nothing from the internet reaches the guest. */
static void announce(void) {
	struct sockaddr_ll a;
	struct ifreq r;
	char line[200], pa[64], ha[32], dev[32];
	unsigned fl, m[6];
	u8 f[28];
	FILE *arp;
	int s;
	if (!guest_ip || !net.gw) return;
	memset(&r, 0, sizeof r);
	snprintf(r.ifr_name, IFNAMSIZ, "%s", net.ifname);
	if (ioctl(ctl, SIOCGIFHWADDR, &r) < 0 || r.ifr_hwaddr.sa_family != ARPHRD_ETHER) return;
	memset(&a, 0, sizeof a);
	a.sll_family = AF_PACKET; a.sll_protocol = htons(0x0806); a.sll_halen = 6;
	a.sll_ifindex = if_nametoindex(net.ifname);
	memcpy(a.sll_addr, BCAST, 6);
	arp = fopen("/proc/net/arp", "r");           /* to the gateway alone if its MAC is known */
	while (arp && fgets(line, sizeof line, arp))
		if (sscanf(line, "%63s %*x %x %31s %*s %31s", pa, &fl, ha, dev) == 4 && inet_addr(pa) == net.gw && (fl & ATF_COM) &&
		    !strcmp(dev, net.ifname) && sscanf(ha, "%x:%x:%x:%x:%x:%x", m, m + 1, m + 2, m + 3, m + 4, m + 5) == 6)
			for (int i = 0; i < 6; i++) a.sll_addr[i] = m[i];
	if (arp) fclose(arp);
	memcpy(f, "\x00\x01\x08\x00\x06\x04\x00\x01", 8);
	memcpy(f + 8, r.ifr_hwaddr.sa_data, 6); memcpy(f + 14, &guest_ip, 4);
	memset(f + 18, 0, 6); memcpy(f + 24, &net.gw, 4);
	s = socket(AF_PACKET, SOCK_DGRAM, 0);
	if (s < 0) return;
	if (sendto(s, f, sizeof f, 0, (struct sockaddr *)&a, sizeof a) < 0 && errno != ENETDOWN) perror("nbwifi: announcement");
	close(s);
}

static void set_guest(uint32_t ip) {
	if (ip == guest_ip) return;
	if (guest_ip) { proxy_arp(SIOCDARP, guest_ip, net.ifname); route(SIOCDELRT, guest_ip); }
	guest_ip = ip;
	if (!ip) return;
	route(SIOCADDRT, ip);
	proxy_arp(SIOCSARP, ip, net.ifname);
	announce();
	say("the guest's address is", ip);
}

/* could the guest have this address? */
static int in_net(uint32_t ip) {
	uint32_t h = ntohl(ip), m = ntohl(net.mask), n = ntohl(net.ip) & m;
	return net.ip && (h & m) == n && h != n && h != (n | ~m) && ip != net.ip && ip != net.gw;
}

/* does a machine answer ARP for it? */
static int taken(uint32_t ip) {
	struct sockaddr_in a;
	int s = socket(AF_INET, SOCK_DGRAM, 0), yes = 0;
	memset(&a, 0, sizeof a);
	a.sin_family = AF_INET; a.sin_port = htons(9); a.sin_addr.s_addr = ip;
	for (int i = 0; i < 12 && !yes && !quit; i++) {
		char line[200], pa[64]; unsigned fl;
		if (i % 5 == 0) sendto(s, "", 1, 0, (struct sockaddr *)&a, sizeof a);
		usleep(100000);
		FILE *f = fopen("/proc/net/arp", "r");
		while (f && fgets(line, sizeof line, f))
			if (sscanf(line, "%63s %*x %x", pa, &fl) == 2 && inet_addr(pa) == ip && (fl & ATF_COM)) yes = 1;
		if (f) fclose(f);
	}
	close(s);
	return yes;
}

static uint32_t pick(void) {
	uint32_t top = ntohl(net.ip) | ~ntohl(net.mask);
	if (want_ip) {
		if (in_net(want_ip)) return want_ip;
		say("not an address of this network, choosing one instead of", want_ip);
	}
	for (int k = 5; k < 40 && !quit; k++) {      /* .250, .249, ... in a /24 */
		uint32_t ip = htonl(top - k);
		if (!in_net(ip)) continue;
		if (!taken(ip)) return ip;
		say("in use:", ip);
	}
	return 0;
}

static void refresh(void) {
	struct net n = look();
	if (!memcmp(&n, &net, sizeof n)) {
		if (net.ip && !guest_ip) set_guest(pick());
		return;
	}
	set_guest(0);
	net = n;
	if (!net.ip) { say("no network yet", 0); return; }
	if (verbose) fprintf(stderr, "nbwifi: %s has %s, gateway %s\n", net.ifname, ipstr(net.ip), ipstr(net.gw));
	put_file("/proc/sys/net/ipv4/ip_forward", "1");
	set_guest(pick());
}

/* ---- the guest's side ---- */

static void to_guest(u8 *f, int len) {
	if (len < 60) { memset(f + len, 0, 60 - len); len = 60; }
	if (write(tap, f, len) < 0 && errno != EAGAIN && errno != EIO) perror("nbwifi: to the guest");
}

static uint16_t ipsum(const u8 *p, int n) {
	uint32_t s = 0;
	for (; n > 1; p += 2, n -= 2) s += rd16(p);
	while (s >> 16) s = (s & 0xFFFF) + (s >> 16);
	return ~s;
}

static void arp_in(const u8 *f, int len) {
	u8 r[60];
	uint32_t spa = ip_at(f + 28), tpa = ip_at(f + 38);
	if (len < 42 || rd16(f + 20) != 1) return;
	/* a probe or an announcement (is my own address free?) gets no answer,
	 * nor do the guest's own and link-local addresses */
	if (!spa || spa == tpa || tpa == guest_ip || (ntohl(tpa) >> 16) == 0xA9FE) return;
	memset(r, 0, sizeof r);
	memcpy(r, f + 6, 6); memcpy(r + 6, GWMAC, 6);
	memcpy(r + 12, "\x08\x06\x00\x01\x08\x00\x06\x04\x00\x02", 10);
	memcpy(r + 22, GWMAC, 6); memcpy(r + 28, &tpa, 4);
	memcpy(r + 32, f + 22, 6); memcpy(r + 38, &spa, 4);
	to_guest(r, 60);
}

static u8 *opt(u8 *o, int code, int len, const void *v) {
	*o++ = code; *o++ = len;
	memcpy(o, v, len);
	return o + len;
}

/* the name servers of /etc/resolv.conf, or the gateway */
static int dns(uint32_t *a, int max) {
	char line[200], s[64];
	int n = 0;
	FILE *f = fopen("/etc/resolv.conf", "r");
	while (f && n < max && fgets(line, sizeof line, f)) {
		uint32_t ip;
		if (sscanf(line, " nameserver %63s", s) == 1 && inet_pton(AF_INET, s, &ip) == 1 && (ntohl(ip) >> 24) != 127) a[n++] = ip;
	}
	if (f) fclose(f);
	if (!n && net.gw) a[n++] = net.gw;
	return n;
}

static void dhcp_in(const u8 *f, int len) {
	static u8 r[700];
	const u8 *d = f + 14 + (f[14] & 15) * 4 + 8, *e = f + len, *o;
	int type = 0;
	uint32_t req = 0, srv = 0;
	if (e - d < 240 || d[0] != 1 || d[1] != 1 || d[2] != 6 || memcmp(d + 236, "\x63\x82\x53\x63", 4)) return;
	for (o = d + 240; o < e && *o != 255; ) {
		if (*o == 0) { o++; continue; }
		if (o + 2 > e || o + 2 + o[1] > e) break;
		if (o[0] == 53 && o[1] == 1) type = o[2];
		if (o[0] == 50 && o[1] == 4) req = ip_at(o + 2);
		if (o[0] == 54 && o[1] == 4) srv = ip_at(o + 2);
		o += 2 + o[1];
	}
	if (!guest_ip) return;                              /* no network yet: let it ask again */
	int ans;
	if (type == 1) ans = 2;                             /* DISCOVER: OFFER */
	else if (type == 3) {                               /* REQUEST: ACK or NAK */
		if (srv && srv != net.ip) return;
		if (!req) req = ip_at(d + 12);
		ans = req == guest_ip ? 5 : 6;
	}
	else if (type == 8) ans = 5;                        /* INFORM */
	else return;

	memset(r, 0, sizeof r);
	memcpy(r, d + 28, 6); memcpy(r + 6, GWMAC, 6); r[12] = 8;
	u8 *ip = r + 14, *udp = ip + 20, *b = udp + 8, *q = b + 240;
	uint32_t to = type == 8 ? ip_at(d + 12) : ans == 6 || (d[10] & 0x80) ? 0xFFFFFFFFu : guest_ip;
	if (to == 0xFFFFFFFFu) memcpy(r, BCAST, 6);
	b[0] = 2; b[1] = 1; b[2] = 6;
	memcpy(b + 4, d + 4, 4);                            /* xid */
	memcpy(b + 10, d + 10, 2);                          /* flags */
	memcpy(b + 12, d + 12, 4);                          /* ciaddr */
	if (ans != 6 && type != 8) memcpy(b + 16, &guest_ip, 4);
	memcpy(b + 28, d + 28, 16);                         /* chaddr */
	memcpy(b + 236, "\x63\x82\x53\x63", 4);
	u8 t = ans;
	q = opt(q, 53, 1, &t);
	q = opt(q, 54, 4, &net.ip);
	if (ans != 6) {
		uint32_t a[3], lease = htonl(86400);
		int n = dns(a, 3);
		if (type != 8) q = opt(q, 51, 4, &lease);
		q = opt(q, 1, 4, &net.mask);
		if (net.gw) q = opt(q, 3, 4, &net.gw);
		if (n) q = opt(q, 6, 4 * n, a);
	}
	*q++ = 255;
	int bl = q - b < 300 ? 300 : q - b;
	wr16(udp, 67); wr16(udp + 2, 68); wr16(udp + 4, 8 + bl);   /* no UDP checksum */
	ip[0] = 0x45; wr16(ip + 2, 28 + bl); ip[8] = 64; ip[9] = 17;
	memcpy(ip + 12, &net.ip, 4); memcpy(ip + 16, &to, 4);
	wr16(ip + 10, ipsum(ip, 20));
	to_guest(r, 42 + bl);
	if (verbose) fprintf(stderr, "nbwifi: DHCP %s: %s %s\n", type == 1 ? "discover" : type == 3 ? "request" : "inform",
	                     ans == 2 ? "offered" : ans == 5 ? "given" : "refused", ipstr(ans == 6 ? req : guest_ip));
}

static void from_guest(const u8 *f, int len) {
	if (len < 14 || (f[6] & 1)) return;
	/* the MiSTer's own DHCP client may try this interface too: it is not the
	 * guest, and must not get the guest's address */
	if (!memcmp(f + 6, tap_mac, 6)) return;
	if (!have_mac || memcmp(guest_mac, f + 6, 6)) { memcpy(guest_mac, f + 6, 6); have_mac = 1; }
	int type = rd16(f + 12);
	if (type == 0x0806 && len >= 42) { arp_in(f, len); return; }
	if (type != 0x0800 || len < 34 || (f[14] >> 4) != 4) return;
	int hl = (f[14] & 15) * 4, tot = rd16(f + 16);
	if (hl < 20 || tot < hl || tot > len - 14) return;
	if (f[23] == 17 && tot >= hl + 8 && !(rd16(f + 20) & 0x1FFF) && rd16(f + 14 + hl + 2) == 67) { dhcp_in(f, 14 + tot); return; }
	if (memcmp(f, GWMAC, 6)) return;                    /* broadcasts stay here */
	uint32_t src = ip_at(f + 26);
	if (src != guest_ip && in_net(src)) set_guest(src); /* an address set by hand in the guest */
	if (src != guest_ip) return;
	if (write(tun, f + 14, tot) < 0 && errno != EAGAIN) perror("nbwifi: from the guest");
}

int main(int argc, char **argv) {
	char fwd[8] = "";
	int c;
	while ((c = getopt(argc, argv, "vg:i:")) != -1) {
		if (c == 'v') verbose = 1;
		else if (c == 'i') want_if = optarg;
		else if (c == 'g' && inet_pton(AF_INET, optarg, &want_ip) == 1) ;
		else { fprintf(stderr, "usage: nbwifi [-v] [-g GUEST_IP] [-i INTERFACE]\n"); return 1; }
	}
	signal(SIGINT, on_sig); signal(SIGTERM, on_sig); signal(SIGHUP, SIG_IGN);
	ctl = socket(AF_INET, SOCK_DGRAM, 0);
	int f = open("/proc/sys/net/ipv4/ip_forward", O_RDONLY);
	if (f >= 0) { if (read(f, fwd, 1) < 1) fwd[0] = 0; close(f); }
	tap = open_if(TAP_IF, IFF_TAP);
	tun = open_if(TUN_IF, IFF_TUN);
	struct ifreq r;
	memset(&r, 0, sizeof r);
	strcpy(r.ifr_name, TAP_IF);
	if (ioctl(ctl, SIOCGIFHWADDR, &r) == 0) memcpy(tap_mac, r.ifr_hwaddr.sa_data, 6);
	say("ready on " TAP_IF, 0);
	long last = -100000, told = 0;
	while (!quit) {
		struct pollfd p[2] = { { .fd = tap, .events = POLLIN }, { .fd = tun, .events = POLLIN } };
		static u8 b[4096];
		int n;
		if (now_ms() - last >= 2000) { refresh(); last = now_ms(); }
		if (now_ms() - told >= 10000) { announce(); told = now_ms(); }
		poll(p, 2, 1000);
		while ((n = read(tap, b, sizeof b)) > 0) from_guest(b, n);
		while ((n = read(tun, b + 14, sizeof b - 14)) > 0) {
			if (n < 20 || (b[14] >> 4) != 4 || !have_mac || ip_at(b + 30) != guest_ip) continue;
			memcpy(b, guest_mac, 6); memcpy(b + 6, GWMAC, 6); b[12] = 8; b[13] = 0;
			to_guest(b, n + 14);
		}
	}
	set_guest(0);
	if (fwd[0] == '0') put_file("/proc/sys/net/ipv4/ip_forward", "0");
	ioctl(tun, TUNSETPERSIST, 0);
	say("stopped", 0);
	return 0;
}
