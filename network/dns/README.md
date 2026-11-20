# DNS

## Decisions

- **Homelab zone: `lab.christianhuth.de`.** Everything in the homelab gets its
  name under it: hosts, KVMs, cluster APIs, services. Because it is a subdomain
  of a domain we own:
  - Let's Encrypt can issue real certificates through the DNS-01 challenge,
    without anything being reachable from the internet (the web UIs of the
    hypervisors, JetKVMs and NAS, plus Kubernetes ingress).
  - It can't clash with mDNS (`.local`), or with a made-up TLD that might be
    delegated publicly one day.
- **Resolver for the whole home network: AdGuard Home on the Raspberry Pi
  PiG, `192.168.0.53`** (later `192.168.20.53` in VLAN 20). busquets hands it out through DHCP, and xavi and
  kroos use it too (see [../README.md](../README.md)). It runs outside the
  cluster, so name resolution keeps working while the hypervisors or
  Kubernetes are down.

- **Records and Let's Encrypt certificates from the first installation on,
  managed as code** like everything else in the lab.
- **`christianhuth.de` is hosted at Cloudflare.** Its API serves the DNS-01
  challenge, and Ansible manages the records.

## Open

- **Where the `lab.christianhuth.de` records live.**

  | Option                                                                                                       | For                                                                                         | Against                                                                                                                                  |
  | ------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
  | DNS rewrites in AdGuard                                                                                      | nothing new to run                                                                          | external-dns needs a community webhook for it; resolves only at home or over VPN                                                          |
  | Own authoritative server for the zone (e.g. PowerDNS, BIND), with AdGuard forwarding `[/lab.christianhuth.de/]<ip>` | external-dns (PowerDNS / RFC2136) can create records from Kubernetes                        | one more service, which also has to run outside the cluster                                                                              |
  | Public DNS of `christianhuth.de`, with private IPs                                                           | resolves everywhere, including over VPN; external-dns supports most DNS providers           | publishes internal addresses; resolvers with DNS-rebinding protection (common on routers) drop answers that contain private IPs          |

  Whichever option holds the A records, the DNS-01 TXT records always go into
  the **public** zone. So the provider hosting `christianhuth.de` needs an
  API, or `_acme-challenge` has to be delegated by CNAME to a provider that has
  one.
- **Naming pattern.** Most devices have names now (busquets, xavi, kroos,
  M5-01..03, JK-01..03, PiG, sos; see [../../hardware](../../hardware/README.md)).
  Still open: a name for the NAS, and how the names map into the zone (e.g.
  `m5-01.lab.christianhuth.de`).
- **A second resolver.** The Pi is the only DNS server, so if it fails, the
  whole home network loses DNS. One option: a second AdGuard Home on the NAS
  (Container Manager), kept in sync with
  [adguardhome-sync](https://github.com/bakito/adguardhome-sync) and handed
  out by DHCP as the second DNS server.
