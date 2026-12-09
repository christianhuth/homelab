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
- **Services in a Kubernetes cluster go below the cluster's name**, e.g.
  `argocd.pep.lab.christianhuth.dev`. The cluster's own external-dns writes
  those records, only in its subdomain, and marks them with the cluster's
  name; the cluster's shared Gateway has a wildcard certificate for it
  ([../../gitops](../../gitops/README.md#baseline)). Ansible's `dns.yml`
  leaves every name below a cluster (inventory group `clusters`) alone.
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

Installed and configured by Ansible: `ansible-playbook
ansible/playbooks/adguard.yml` (role `adguard`, settings in
[ansible/inventory/host_vars/pig.yml](../../ansible/inventory/host_vars/pig.yml)).
Only AdGuard Home itself; the OS below it is still set up by hand (see
[../../TODO.md](../../TODO.md)).

- **Web UI: `https://adguard.lab.christianhuth.dev`**, with a Let's Encrypt
  certificate for PiG's names; plain HTTP redirects there. The same name
  serves DNS over HTTPS (`/dns-query`); DNS over TLS and QUIC are off.
  Login: `adguard_admin_user` with `adguard_admin_password` (secrets).
- **Changes in the web UI get overwritten** on the next run. Settings belong
  in `host_vars/pig.yml`; whatever isn't there is AdGuard's default.
- **Updates:** a new `adguard_version` and `adguard_sha256` (from the
  release's `checksums.txt`), then the playbook. AdGuard's own updater is off.
  Since v1.0 minor releases may break things too, so read the release notes
  first. AdGuard rewrites its configuration in its own order on every start,
  and the template follows that order. If a new version writes it
  differently, every run sees a change and restarts AdGuard: take the new
  order from the file AdGuard wrote.
- **Certificate:** AdGuard Home has no ACME client of its own. The playbook
  orders a new one within 30 days of expiry, so run it in time (TODO.md).
- **Runs as** the system user `adguardhome` from `/opt/adguardhome`
  (service `adguardhome`), not as root.
- **PiG updates itself** every night (`playbooks/pig.yml`): installed at
  03:30, and when an update needs a reboot, PiG reboots at 04:00. The home
  then has no DNS for about a minute.
- **Way back** to the installation from before Ansible (`/opt/AdGuardHome`,
  service `AdGuardHome`, still on the Pi):
  `sudo systemctl disable --now adguardhome && sudo systemctl enable --now AdGuardHome`.

Settings the lab depends on:

- **Upstream mode: `load_balance` or `parallel`, not `fastest_addr`**
  (`adguard_upstream_mode`; in the web UI "Load-balancing", "Parallel
  requests", "Fastest IP address"). With `fastest_addr`, AdGuard Home tests
  every address in an answer and passes on only the quickest one. A name
  with several A records, such as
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
