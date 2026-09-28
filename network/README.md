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
