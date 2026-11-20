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
| ether7 | D0:EA:11:DA:DD:15 | 7           | NAS                    |
| ether8 | D0:EA:11:DA:DD:16 | 8           | kroos                  |
| sfp1   | D0:EA:11:DA:DD:17 | --          | --                     |
| sfp2   | D0:EA:11:DA:DD:18 | --          | --                     |

### kroos

| Port   | MAC               | Patch panel | Device                 |
| ------ | ----------------- | ----------- | ---------------------- |
| ether1 | D0:EA:11:DA:AB:1D | 17          | xavi                   |
| ether2 | D0:EA:11:DA:AB:1E | 18          | Raspberry Pi (AdGuard) |
| ether3 | D0:EA:11:DA:AB:1F | 19          | JK-01                  |
| ether4 | D0:EA:11:DA:AB:20 | 20          | JK-02                  |
| ether5 | D0:EA:11:DA:AB:21 | 21          | JK-03                  |
| ether6 | D0:EA:11:DA:AB:22 | 22          | docking station        |
| ether7 | D0:EA:11:DA:AB:23 | 23          | desktop PC             |
| ether8 | D0:EA:11:DA:AB:24 | 24          | busquets               |
| sfp1   | D0:EA:11:DA:AB:25 | --          | --                     |
| sfp2   | D0:EA:11:DA:AB:26 | --          | --                     |
