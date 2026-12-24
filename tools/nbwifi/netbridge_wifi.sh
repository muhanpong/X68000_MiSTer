#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# MiSTer NetBridge over Wi-Fi: the emulated machine gets an address of the
# Wi-Fi network and the MiSTer passes its packets on (IPv4).  See nbwifi.c.
# NetBridge itself (Scripts/netbridge.sh) must be installed.
#
# Run this from the Scripts menu to turn it on: it starts now and at every
# boot.  Run it again to turn it off, which puts NetBridge back on the cable.
#   netbridge_wifi.sh on | off | status
#
# Settings go into /media/fat/Scripts/.config/nbwifi/nbwifi.conf:
#   GUEST_IP=192.168.0.240   the emulated machine's address (default: a free
#                            one, counting down from .250)
#   NET_IF=wlan1             the network interface (default: the one with the
#                            default route)
FAT=${FAT:-/media/fat}
SCRIPTS=$FAT/Scripts
BIN=$SCRIPTS/.config/nbwifi/nbwifi
CONF=$SCRIPTS/.config/nbwifi/nbwifi.conf
NB=$SCRIPTS/netbridge.sh
NBCONF=$SCRIPTS/.config/netbridge/netbridge.conf
LOG=/tmp/nbwifi.log
STARTUP=$FAT/linux/user-startup.sh
LINE="[ -f $SCRIPTS/netbridge_wifi.sh ] && /bin/sh $SCRIPTS/netbridge_wifi.sh start"

is_on() { [ -f "$STARTUP" ] && grep -q "netbridge_wifi.sh start" "$STARTUP"; }

start() {
	GUEST_IP=; NET_IF=
	[ -f "$CONF" ] && . "$CONF"
	chmod +x "$BIN" 2>/dev/null
	killall nbwifi 2>/dev/null && sleep 1
	"$BIN" -v ${GUEST_IP:+-g "$GUEST_IP"} ${NET_IF:+-i "$NET_IF"} > "$LOG" 2>&1 < /dev/null &
}

drop_line() {
	is_on || return
	grep -v "netbridge_wifi.sh start" "$STARTUP" > "$STARTUP.tmp"
	cat "$STARTUP.tmp" > "$STARTUP" && rm -f "$STARTUP.tmp"
}

# NetBridge's own settings: the lines this script puts there end in "# wifi",
# and the ones they replace are kept behind "#wifi# "
nb_conf() {
	[ -f "$NBCONF" ] || : > "$NBCONF"
	grep -v "# wifi$" "$NBCONF" | sed 's/^#wifi# //' > "$NBCONF.tmp"
	if [ "$1" = on ]; then
		sed 's/^\(NET_IF=\|HOST_LINK=\)/#wifi# \1/' "$NBCONF.tmp" > "$NBCONF"
		printf 'NET_IF=nbwifi   # wifi\nHOST_LINK=no    # wifi\n' >> "$NBCONF"
	else
		cat "$NBCONF.tmp" > "$NBCONF"
	fi
	rm -f "$NBCONF.tmp"
}

turn_on() {
	[ -f "$NB" ] || { echo "$NB is missing: install MiSTer NetBridge first."; exit 1; }
	[ -f "$BIN" ] || { echo "$BIN is missing."; exit 1; }
	drop_line
	[ -f "$STARTUP" ] || printf '#!/bin/sh\n' > "$STARTUP"
	echo "$LINE" >> "$STARTUP"
	nb_conf on
	start
	sh "$NB" on > /dev/null
	echo "NetBridge over Wi-Fi is ON: it runs now and starts at every boot."
	sleep 4
}

turn_off() {
	drop_line
	killall nbwifi 2>/dev/null
	nb_conf off
	if grep -q "netbridge.sh daemon" "$STARTUP" 2>/dev/null; then sh "$NB" on > /dev/null; fi
	echo "NetBridge over Wi-Fi is OFF. NetBridge is back on the network cable."
}

status() {
	if is_on; then echo "NetBridge over Wi-Fi is ON."; else echo "NetBridge over Wi-Fi is OFF."; fi
	if [ -n "$(pidof nbwifi)" ]; then echo "nbwifi is running:"; else echo "nbwifi is not running."; fi
	[ -f "$LOG" ] && tail -n 8 "$LOG"
	[ -f /tmp/netbridge.log ] && tail -n 3 /tmp/netbridge.log
}

case "$1" in
on)     turn_on; status ;;
off)    turn_off ;;
start)  start ;;
status) status ;;
"")     if is_on; then turn_off; else turn_on; status; fi ;;
*)      echo "usage: netbridge_wifi.sh [on | off | status]"; exit 1 ;;
esac
exit 0
