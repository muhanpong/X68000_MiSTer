#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# nbwifi with the real NetBridge helper, in three network namespaces:
#   nbt_guest (the emulated machine)  --shared area--  nbt_mister  --wlan0--  nbt_lan
# nbt_lan has the router (.1) and another machine on .250.  Needs root, iproute2,
# busybox, dhcpcd (NetBSD's DHCP client), python3 and a C compiler.
# usage: run.sh NETBRIDGE_DIR [NBWIFI_BINARY]   (a checkout of MiSTer_NetBridge)
cd "$(dirname "$0")" || exit 1
NB=$1; W=$(mktemp -d); bad=0; T=nbt$$; I=ne$$   # several can run at once
G="ip netns exec ${T}_guest"; M="ip netns exec ${T}_mister"; L="ip netns exec ${T}_lan"
clean() {
	[ -n "$PIDS" ] && kill $PIDS 2>/dev/null
	$G dhcpcd -q -x $I > /dev/null 2>&1
	for n in guest mister lan; do ip netns pids ${T}_$n 2>/dev/null | xargs -r kill 2>/dev/null; done
	sleep 0.3; for n in guest mister lan; do ip netns del ${T}_$n 2>/dev/null; done
}
trap clean EXIT
ok() { if eval "$2" > "$W/out" 2>&1; then echo "ok    $1"; else echo "FAIL  $1"; sed 's/^/        /' "$W/out" | tail -5; bad=1; fi; }

if [ -n "$2" ]; then cp "$2" "$W/nbwifi"; else gcc -O2 -Wall -Wextra -o "$W/nbwifi" ../nbwifi.c || exit 1; fi
gcc -O2 -o "$W/core" core.c || exit 1
# the helper as it is, but for where the shared area is
sed 's#"/dev/mem"#getenv("SHM")#; s#mfd, SHM_PHYS#mfd, 0#; s#<stdio.h>#<stdio.h>\n\#include <stdlib.h>#' "$NB/helper/netbridge.c" > "$W/netbridge.c"
gcc -O2 -o "$W/netbridge" "$W/netbridge.c" 2> "$W/helper.log" || { cat "$W/helper.log"; exit 1; }
head -c 12288 /dev/zero > "$W/shm"; export SHM=$W/shm

for n in guest mister lan; do ip netns add ${T}_$n; ip -n ${T}_$n link set lo up; done
ip -n ${T}_mister link add wlan0 type veth peer name lan0 netns ${T}_lan
ip -n ${T}_lan addr add 192.168.77.1/24 dev lan0; ip -n ${T}_lan addr add 192.168.77.250/24 dev lan0; ip -n ${T}_lan link set lan0 up
WMAC=$(ip -n ${T}_mister -o link show wlan0 | sed 's/.*ether \([0-9a-f:]*\).*/\1/')

$M "$W/nbwifi" -v > "$W/nbwifi.log" 2>&1 & PIDS="$PIDS $!"
sleep 0.5
$M "$W/netbridge" -v -n nbwifi > "$W/netbridge.log" 2>&1 & PIDS="$PIDS $!"
$G "$W/core" "$SHM" $I & PIDS="$PIDS $!"
sleep 1
ip -n ${T}_guest link set $I address 02:4e:45:58:33:01 up
# the Wi-Fi comes up after everything else, as at boot
ip -n ${T}_mister link set wlan0 up; ip -n ${T}_mister addr add 192.168.77.57/24 dev wlan0; ip -n ${T}_mister route add default via 192.168.77.1
# every frame the network sees must come from the MiSTer's MAC, or an access point would drop it
$L python3 -c "
import socket,sys
s=socket.socket(socket.AF_PACKET,socket.SOCK_RAW,socket.htons(3)); s.bind(('lan0',0))
while 1:
    f,a=s.recvfrom(4096)
    if a[2]!=4: print(f[6:12].hex(':'),flush=True)" > "$W/macs" & PIDS="$PIDS $!"
mkdir "$W/www" "$W/gwww"; head -c 3000000 /dev/urandom > "$W/www/f"; head -c 1000000 /dev/urandom > "$W/gwww/g"
$L busybox httpd -f -p 80 -h "$W/www" & PIDS="$PIDS $!"

ok "dhcpcd gets an address" "$G timeout 40 dhcpcd -4 -1 -L -d -t 30 --noconfigure $I; $G timeout 40 dhcpcd -4 -1 -L -t 30 -C resolv.conf $I"
IP=$(ip -n ${T}_guest -4 -o addr show $I | sed -n 's/.*inet \([0-9.]*\).*/\1/p'); echo "      $IP"
ok "a free one: .250 is in use, so .249" "[ '$IP' = 192.168.77.249 ]"
ok "with the router as its gateway" "ip -n ${T}_guest route | grep '^default via 192.168.77.1 '"
ok "the MiSTer's own DHCP client gets nothing there" "! $M busybox udhcpc -n -q -t 2 -T 1 -i nbwifi -s /bin/true"
ok "ping the router" "$G ping -c 3 -W 2 192.168.77.1"
ok "ping another machine" "$G ping -c 2 -W 2 192.168.77.250"
ok "ping the MiSTer" "$G ping -c 2 -W 2 192.168.77.57"
ok "ping from the network" "$L ping -c 2 -W 3 $IP"
ok "ping from the MiSTer" "$M ping -c 2 -W 2 $IP"
ok "full-size packets" "$G ping -c 2 -W 2 -s 1472 -M do 192.168.77.1"
ok "download 3 MB" "$G busybox wget -q -O $W/f http://192.168.77.1/f && cmp $W/f $W/www/f"
$G busybox httpd -f -p 80 -h "$W/gwww" & PIDS="$PIDS $!"; sleep 0.3
ok "a machine of the network downloads 1 MB from the guest" "$L busybox wget -q -O $W/g http://$IP/g && cmp $W/g $W/gwww/g"
ok "the MiSTer downloads it too" "$M busybox wget -q -O $W/g2 http://$IP/g && cmp $W/g2 $W/gwww/g"
ok "the router knows the guest by the MiSTer's MAC" "ip -n ${T}_lan neigh show $IP | grep -i $WMAC"
ip -n ${T}_lan neigh del $IP dev lan0; sleep 11
ok "the router hears of it again without asking" "ip -n ${T}_lan neigh show $IP | grep -i $WMAC"
ok "no frame from another MAC on the air" "[ -s $W/macs ] && ! grep -v $WMAC $W/macs"
ip -n ${T}_mister addr del 192.168.77.57/24 dev wlan0; ip -n ${T}_mister addr add 192.168.77.60/24 dev wlan0; ip -n ${T}_mister route replace default via 192.168.77.1; sleep 6
ok "still there after the MiSTer's address changed" "$G ping -c 3 -W 3 192.168.77.1"
$G dhcpcd -q -x $I > /dev/null 2>&1; ip -n ${T}_guest addr flush dev $I
ip -n ${T}_guest addr add 192.168.77.99/24 dev $I; ip -n ${T}_guest route replace default via 192.168.77.1
ok "an address set by hand in the guest" "$G ping -c 3 -W 2 192.168.77.1 && $L ping -c 1 -W 3 192.168.77.99"
echo "--- nbwifi's log"; cat "$W/nbwifi.log"; echo "--- netbridge's log"; cat "$W/netbridge.log"
[ $bad = 0 ] && echo PASS || echo FAIL
exit $bad
