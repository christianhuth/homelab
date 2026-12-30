# Switches

## Preparations

```bash
# on xavi
/ip/address/add address=192.168.0.8/24 interface=bridge comment="mgmt provisorisch"

# on kroos
/ip/address/add address=192.168.0.6/24 interface=bridge comment="mgmt provisorisch"

# on both
/ip/route/add dst-address=0.0.0.0/0 gateway=192.168.0.1 comment="default provisorisch"
/ip/dns/set servers=192.168.0.53
```

## Port assignments

### xavi

| Port   | MAC               | Patch panel | Device                 |
| ------ | ----------------- | ----------- | ---------------------- |
| ether1 | D0:EA:11:DA:DD:0F | 1           | M5-01                  |
| ether2 | D0:EA:11:DA:DD:10 | 2           | M5-01                  |
| ether3 | D0:EA:11:DA:DD:11 | 3           | M5-02                  |
| ether4 | D0:EA:11:DA:DD:12 | 4           | M5-02                  |
| ether5 | D0:EA:11:DA:DD:13 | 5           | M5-03                  |
| ether6 | D0:EA:11:DA:DD:14 | 6           | M5-03                  |
| ether7 | D0:EA:11:DA:DD:15 | 7           | nas                    |
| ether8 | D0:EA:11:DA:DD:16 | 8           | kroos                  |
| sfp1   | D0:EA:11:DA:DD:17 | --          | --                     |
| sfp2   | D0:EA:11:DA:DD:18 | --          | --                     |

### kroos

| Port   | MAC               | Patch panel | Device                 |
| ------ | ----------------- | ----------- | ---------------------- |
| ether1 | D0:EA:11:DA:AB:1D | 17          | xavi                   |
| ether2 | D0:EA:11:DA:AB:1E | 18          | PiG                    |
| ether3 | D0:EA:11:DA:AB:1F | 19          | JK-01                  |
| ether4 | D0:EA:11:DA:AB:20 | 20          | JK-02                  |
| ether5 | D0:EA:11:DA:AB:21 | 21          | JK-03                  |
| ether6 | D0:EA:11:DA:AB:22 | 22          | docking station        |
| ether7 | D0:EA:11:DA:AB:23 | 23          | sos                    |
| ether8 | D0:EA:11:DA:AB:24 | 24          | busquets               |
| sfp1   | D0:EA:11:DA:AB:25 | --          | --                     |
| sfp2   | D0:EA:11:DA:AB:26 | --          | --                     |

## A device gets no address

busquets hands out the addresses (DHCP server `defconf` on its bridge);
xavi and kroos only pass the requests on. Work from busquets towards the
device, in a terminal on each device (WebFig, WinBox or SSH):

```routeros
# busquets: did the request arrive, and was there an answer?
/ip dhcp-server lease print where mac-address=<MAC>
/log print where topics~"dhcp"
/interface bridge host print where mac-address=<MAC>

# kroos or xavi: does the device's port have a link (flag R), at which speed,
# and has the switch seen the device's MAC on it?
/interface ethernet print where name=ether6
/interface ethernet monitor ether6 once
/interface bridge host print where on-interface=ether6
/log print where topics~"interface"
```

If busquets never sees the MAC, the problem is between the device and the
switch. A device that shows a link while the switch port has none (not
running, no "link up" in the log, no MAC) has a cable or a port that only
works in one direction. To tell them apart, put the same device and cable
on another port, and another device on this port. A port that stays dark
with every cable may only hang (kroos ether6, see
[../hardware/README.md](../hardware/README.md#mikrotik-crs310-8g2s-x2)):

```routeros
/interface ethernet disable ether6
/interface ethernet enable ether6
```

A link that comes up at 100 Mbit/s instead of 1 or 2.5 Gbit/s means only two
of the four wire pairs work: a cable or plug going bad, or a port.
