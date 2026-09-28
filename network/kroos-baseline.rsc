# 2026-09-22 21:15:29 by RouterOS 7.24.4
# software id = REDACTED
#
# model = CRS310-8G+2S+
# serial number = REDACTED
/interface bridge add admin-mac=D0:EA:11:DA:AB:1D auto-mac=no comment=defconf name=bridge
/interface bridge port add bridge=bridge comment=defconf interface=ether1
/interface bridge port add bridge=bridge comment=defconf interface=ether2
/interface bridge port add bridge=bridge comment=defconf interface=ether3
/interface bridge port add bridge=bridge comment=defconf interface=ether4
/interface bridge port add bridge=bridge comment=defconf interface=ether5
/interface bridge port add bridge=bridge comment=defconf interface=ether6
/interface bridge port add bridge=bridge comment=defconf interface=ether7
/interface bridge port add bridge=bridge comment=defconf interface=ether8
/interface bridge port add bridge=bridge comment=defconf interface=sfp-sfpplus1
/interface bridge port add bridge=bridge comment=defconf interface=sfp-sfpplus2
/ip address add address=192.168.0.6/24 comment="mgmt provisorisch" interface=bridge network=192.168.0.0
/ip dns set servers=192.168.0.53
/ip route add comment="default provisorisch" dst-address=0.0.0.0/0 gateway=192.168.0.1
/ip service set ftp disabled=yes
/ip service set telnet disabled=yes
/ip service set www disabled=yes
/ip service set api disabled=yes
/ipv6 nd
# automatic dns option advertising is not started, re-apply dns config
set [ find default=yes ] advertise-dns=yes
/system clock set time-zone-name=Europe/Stockholm
/system identity set name=kroos
/system ntp client set enabled=yes
/system ntp client servers add address=pool.ntp.org
/system routerboard settings set auto-upgrade=yes
