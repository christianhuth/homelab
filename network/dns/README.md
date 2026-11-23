# DNS

## Decisions

- **Homelab zone: `lab.christianhuth.dev`.** Everything in the homelab gets its
  name under it: hosts, KVMs, cluster APIs, services. Because it is a subdomain
  of a domain we own:
  - Let's Encrypt can issue real certificates through the DNS-01 challenge,
    without anything being reachable from the internet (the web UIs of the
    hypervisors, JetKVMs and NAS, plus Kubernetes ingress).
  - It can't clash with mDNS (`.local`), or with a made-up TLD that might be
    delegated publicly one day.
- **A domain of its own for the lab: `christianhuth.dev`, not a subdomain of
  `christianhuth.de`.** A Cloudflare API token can only be limited to a whole
  zone (separate zones for subdomains need Cloudflare Enterprise). A token for
  `christianhuth.de` could change every record there, including mail and the
  website. The lab's tokens end up on the nodes and later in Kubernetes, so
  they must not reach the main domain.
- **`.dev` is HSTS-preloaded.** Browsers open every name under it only over
  HTTPS and don't let you click through a certificate warning. So every web UI
  reached by its lab name needs a valid certificate. Until a device has one,
  reach it by IP.
- **Records: A records in the public zone `christianhuth.dev` at
  Cloudflare**, set to "DNS only" (the proxy doesn't work with private IPs).
  Ansible manages the records under `lab` and leaves the rest of the zone
  alone. The internal addresses become public that way, but they are in this
  public repo anyway. Let's Encrypt's DNS-01 TXT records go into the same zone.
- **Records and Let's Encrypt certificates from the first installation on,
  managed as code** like everything else in the lab.
- **Names in the zone are the inventory names**
  ([../../ansible/inventory/hosts.yml](../../ansible/inventory/hosts.yml)):
  `m5-01.lab.christianhuth.dev`, `busquets.lab.christianhuth.dev`, ...
- **Services on a device go one level below its name**, e.g.
  `plex.nas.lab.christianhuth.dev`. Such a device gets a wildcard record
  (`*.nas.lab.christianhuth.dev`) and a certificate for its name and the
  wildcard below it, so a new service needs neither a new record nor a new
  certificate. The wildcard only covers that device's names, not the rest of
  the lab.
- **Resolver for the whole home network: AdGuard Home on the Raspberry Pi
  PiG, `192.168.0.53`** (later `192.168.20.53` in VLAN 20). busquets hands it
  out through DHCP, and xavi and kroos use it too (see
  [../README.md](../README.md)). It runs outside the cluster, so name
  resolution keeps working while the hypervisors or Kubernetes are down.

Considered and dropped for the records: rewrites in AdGuard (resolve only at
home or over VPN, no external-dns support without a community webhook) and an
own authoritative DNS server (one more service, which would also have to run
outside the cluster).

## AdGuard Home on PiG

Set up by hand for now, in its web UI (`http://192.168.0.53`). Moving it to
Ansible is in [../../TODO.md](../../TODO.md), together with a certificate:
`adguard.lab.christianhuth.dev` points to PiG as well, but like every name
under `.dev` it only opens in a browser once AdGuard Home serves a valid
certificate. Settings the lab depends on:

- **Upstream mode: "Load-balancing" or "Parallel requests", not "Fastest IP
  address"** (*Settings → DNS settings → Upstream DNS servers*). With
  "Fastest IP address", AdGuard Home tests every address in an answer and
  passes on only the quickest one. A name with several A records, such as
  `pve.lab.christianhuth.dev` (one per Proxmox node), then resolves to a
  single node, and clients can't fall back to another one when it is down.
  It hits every such name, `cloudflare.com` included.

  Check: `dig +short pve.lab.christianhuth.dev @192.168.0.53` lists all three
  nodes.

## Open

- **A second resolver.** The Pi is the only DNS server, so if it fails, the
  whole home network loses DNS. One option: a second AdGuard Home on the NAS
  (Container Manager), kept in sync with
  [adguardhome-sync](https://github.com/bakito/adguardhome-sync) and handed
  out by DHCP as the second DNS server.
