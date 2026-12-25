# nbwifi: NetBridge over Wi-Fi

[MiSTer NetBridge](https://github.com/jnngill/MiSTer_NetBridge) gives a core's
network card (here the NE2000 of the X68030MMU build) the MiSTer's network
port. It sends the guest's frames as they are, from the guest's own MAC
address, and an access point drops frames from a MAC that has not joined it:
NetBridge needs the cable. A bridge in Linux would not change that, and the
MiSTer kernel has neither a bridge nor NAT.

`nbwifi` uses what the kernel does have, TUN/TAP and IPv4 forwarding. The
NetBridge helper, unchanged, talks to a TAP interface in place of `eth0`;
`nbwifi` answers the guest's ARP and DHCP there and hands its IPv4 packets to
the kernel, which sends them out of `wlan0` and answers ARP for the guest's
address there. The guest has an address of the Wi-Fi network, can use the
network and the internet, and other machines and the MiSTer can connect to it.

* IPv4 unicast only: no IPv6, and broadcasts and multicasts (mDNS, Windows
  name lookup) do not cross.
* The address: the first free one counting down from .250, as DHCP. The
  router does not know that it is taken; if its DHCP range goes that far, set
  one outside it (`GUEST_IP=`, below).
* Every 10 s it asks for the gateway's address in the guest's name, so that
  the gateway does not forget where the guest is.
* While it is on, IPv4 forwarding is on in the MiSTer.

## Installing

NetBridge must be installed (`Scripts/netbridge.sh`). Copy to the MiSTer's SD
card (`/media/fat`):

* `netbridge_wifi.sh` to `Scripts/`
* `nbwifi` (from `make`, needs `arm-linux-gnueabihf-gcc`) to
  `Scripts/.config/nbwifi/`

and run `netbridge_wifi` from the Scripts menu: it starts now and at every
boot. Again turns it off and NetBridge back to the cable. From a shell:
`netbridge_wifi.sh on | off | status`. Log: `/tmp/nbwifi.log`.

Optional `Scripts/.config/nbwifi/nbwifi.conf`:

    GUEST_IP=192.168.0.240
    NET_IF=wlan1

## Test

`test/run.sh NETBRIDGE_DIR [BINARY]` (root, iproute2, busybox, dhcpcd,
python3): the guest, the MiSTer and the Wi-Fi network as three network
namespaces, with NetBridge's own helper and a stand-in for the core's side of
its shared area. DHCP with NetBSD's client, pings in every direction, 1,472
byte packets, a 3 MB download and a 1 MB upload compared, a change of the
MiSTer's address, the MiSTer's own DHCP client on the TAP interface, an
address set by hand in the guest, that the router hears of the guest without
asking, and that no frame reaches the network from another MAC than the
MiSTer's: 18 checks, all pass,
also with the ARM program under qemu-user. On a MiSTer on Wi-Fi
(25 December 2026, reported by the user) NetBSD 10.2 on the X68030MMU build gets
its address by DHCP through it; speed and long use are not measured.
