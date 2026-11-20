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
- **Resolver for the whole home network: AdGuard Home on the Raspberry Pi,
  `192.168.0.53`.** busquets hands it out through DHCP, and xavi and kroos use
  it too (see [../README.md](../README.md)). It runs outside the cluster, so
  name resolution keeps working while the hypervisors or Kubernetes are down.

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
- **Naming pattern.** The network devices already have names (busquets, xavi,
  kroos). Still open: the names for the mini PCs, the JetKVMs, the Pi and the
  NAS. Also open: whether numbered aliases (e.g. `node1` for the host at
  `.11`) should go next to them.
- **A second resolver.** The Pi is the only DNS server, so if it fails, the
  whole home network loses DNS. One option: a second AdGuard Home on the NAS
  (Container Manager), kept in sync with
  [adguardhome-sync](https://github.com/bakito/adguardhome-sync) and handed
  out by DHCP as the second DNS server.
