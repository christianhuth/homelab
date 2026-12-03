# Ansible

Ansible sets up the platform layer of the homelab: the MikroTiks, the DNS
records at Cloudflare and whatever platform runs on the nodes (for now
Proxmox). Everything above that layer is meant to run on Kubernetes.

## Setup

1. `direnv allow` in the repo. The dev shell (`../flake.nix`) brings
   ansible-core with the Python libraries the modules need (librouteros),
   sops, age-plugin-yubikey and jetkvm-cli (`jetkvm`, built from a fixed
   commit). It also sets `ANSIBLE_CONFIG`, so
   [ansible.cfg](ansible.cfg) applies from any directory.
2. The collections from [requirements.yml](requirements.yml) install
   themselves: the dev shell reinstalls them into `collections/` (not in git)
   whenever `requirements.yml` changed since the last install. To change a
   collection or its version, edit `requirements.yml` only.
3. Plug in the YubiKey. Every run decrypts the secrets with it, without PIN
   or touch (see [../security/SOPS.md](../security/SOPS.md)).

## MikroTik access (once per device, by hand)

Ansible logs in to the MikroTiks as the user `ansible`, over SSH and over the
API. That user is the one thing set up by hand, on busquets, xavi and kroos:

```
/user add name=ansible group=full address=192.168.0.0/24 comment="Ansible, homelab repo" password="<password of this device>"
```

Every device has its own password, from `routeros_ansible_passwords` in the
secrets. `address=` lets the user in from the LAN only. To get a password into
the clipboard without it showing up anywhere (no editor tab, no terminal
output):

```bash
sops decrypt --extract '["routeros_ansible_passwords"]["busquets"]' \
  ansible/inventory/group_vars/all/secrets.sops.yaml | wl-copy   # or: xclip -selection clipboard
``` Then log in once per device
with `ssh ansible@<ip>` (and `/quit`). That checks the user and puts the
device's SSH host key into `~/.ssh/known_hosts`, which Ansible verifies.

After that, `playbooks/mikrotik-certs.yml` gives every device a Let's Encrypt
certificate and turns on the API over TLS.

## NAS access (once, by hand)

`playbooks/nas-certs.yml` logs in to DSM's web API as the user `ansible`:
in DSM, *Control Panel → User & Group*, create `ansible` in the group
*administrators* (importing certificates needs it), without two-factor login,
with the password from `nas_ansible_password`. Too many failed logins make DSM
block the IP (*Control Panel → Security → Protection*).

Every service in `nas_services` is reachable at
`https://<name>.nas.lab.christianhuth.dev`. For Plex, set the address once in
Plex itself, so its apps know it: *Settings → Network → Custom server access
URLs*: `https://plex.nas.lab.christianhuth.dev:443`.

## Layout

| Path                                          | What                                                           |
| --------------------------------------------- | -------------------------------------------------------------- |
| `ansible.cfg`                                 | inventory, local collections, the SOPS vars plugin             |
| `requirements.yml`                            | collections, pinned                                            |
| `inventory/hosts.yml`                         | every device, grouped: `mikrotik` (`routers`, `switches`), `services`, `kvms`, `nodes`, plus one group for the platform on the nodes (`proxmox`); `clusters`: Kubernetes APIs, for their DNS records only |
| `inventory/group_vars/all/vars.yml`           | Cloudflare zone, lab domain, DNS server                        |
| `inventory/group_vars/all/network.yml`        | the IP plan as data: VLANs and WireGuard networks              |
| `inventory/group_vars/all/secrets.sops.yaml`  | secrets, encrypted (`sops edit ...`)                           |
| `inventory/group_vars/all/acme.sops.yaml`     | Let's Encrypt account key, encrypted                           |
| `inventory/group_vars/mikrotik.yml`           | how Ansible reaches the MikroTiks (SSH and API), admin networks, services |
| `inventory/host_vars/busquets.yml`            | busquets' transition gateways and DHCP networks                |
| `inventory/host_vars/nas.yml`                 | DSM's API port and user, the NAS's services and their ports    |
| `inventory/host_vars/pig.yml`                 | PiG: its `adguard` name, how Ansible logs in, AdGuard Home's version and settings |
| `inventory/group_vars/proxmox.yml`            | Proxmox: installation (ISO version, keyboard, disk, root's SSH key), how Ansible logs in to the nodes, repositories |
| `playbooks/`                                  | one playbook per job                                           |
| `roles/proxmox/`                              | Proxmox VE on the nodes, used by `playbooks/proxmox.yml`; one task file and one tag per part |
| `roles/adguard/`                              | AdGuard Home on PiG, used by `playbooks/adguard.yml`           |
| `roles/unattended_upgrades/`                  | automatic updates for Debian hosts at fixed times, used by `playbooks/pig.yml` |

## Secrets

| Name                        | What                                                                          |
| --------------------------- | ----------------------------------------------------------------------------- |
| `cloudflare_api_token`      | Cloudflare API token, template "Edit zone DNS", zone `christianhuth.dev` only |
| `proxmox_root_password`     | root on the Proxmox nodes                                                     |
| `routeros_ansible_passwords` | the `ansible` user on the MikroTiks, one password per device: `{busquets: ..., xavi: ..., kroos: ...}` |
| `jetkvm_passwords` | the JetKVMs' local password, one per device: `{jk-01: ..., jk-02: ..., jk-03: ...}` |
| `nas_ansible_password` | the DSM user `ansible` on the NAS |
| `pig_sudo_password` | sudo on PiG for the user Ansible logs in as (for now `huthcn`) |
| `adguard_admin_password` | AdGuard Home's web UI, user `adguard_admin_user` |
| `acme_account_key` (in `acme.sops.yaml`) | Let's Encrypt account key, generated once; a new one with `playbooks/acme-account-key.yml` |

## Playbooks

| Playbook              | What                                                   |
| --------------------- | ------------------------------------------------------ |
| `playbooks/check.yml` | can Ansible decrypt the secrets, and are they all set? |
| `playbooks/dns.yml`   | A records `<name>.lab.christianhuth.dev` at Cloudflare for every device with an address; removes stale ones under `lab` |
| `playbooks/acme-account-key.yml` | a new key for the Let's Encrypt account (production and staging CA), stored straight in `acme.sops.yaml`; the account and its certificates stay, the old key stops working |
| `playbooks/mikrotik-certs.yml` | Let's Encrypt certificates for the MikroTiks (DNS-01 at Cloudflare, upload over SSH), for WebFig and the API; renews 30 days before expiry |
| `playbooks/jetkvm-certs.yml` | Let's Encrypt certificates for the JetKVMs' web UI (DNS-01 at Cloudflare, set through their API with jetkvm-cli); renews 30 days before expiry |
| `playbooks/nas-certs.yml` | the NAS behind its names: Let's Encrypt certificate for `nas.lab.christianhuth.dev` and `*.nas.lab.christianhuth.dev` (DSM's default certificate), and one rule in DSM's reverse proxy per service in `nas_services` |
| `playbooks/proxmox-isos.yml` | one installation ISO per Proxmox node (Proxmox VE + answer file), in `platforms/proxmox/isos/`; see [../platforms/proxmox](../platforms/proxmox/README.md) |
| `playbooks/proxmox.yml` | Proxmox VE on the installed nodes (`roles/proxmox`): root's SSH keys, free package repositories, nic1's storage address, DNS server, the web UI on port 443, the cluster `lab`, Let's Encrypt certificates that Proxmox renews itself, Ceph (tags `ceph-install`, `ceph-init`, `ceph-mon`, `ceph-osd`, `ceph-pool`); one node at a time |
| `playbooks/proxmox-update.yml` | every package on the Proxmox nodes to the newest version, one node at a time; reboots only for a new kernel, with Ceph on `noout`, and waits for quorum and `HEALTH_OK` |
| `playbooks/adguard.yml` | AdGuard Home on PiG (`roles/adguard`): the version from `host_vars/pig.yml`, its configuration, a Let's Encrypt certificate for its web UI; see [../network/dns](../network/dns/README.md#adguard-home-on-pig) |
| `playbooks/pig.yml` | PiG's OS, as far as it is in Ansible yet: automatic updates (`roles/unattended_upgrades`), installed at 03:30, a reboot at 04:00 only when an update needs one |
| `playbooks/tasks/` | shared steps: `acme-check.yml` (does a device need a new certificate?), `acme-certificate.yml` (order one via DNS-01), `tls-check.yml` (does it validate?) |
| `playbooks/mikrotik.yml` | over the API: identity, IPv6 off, services, the `ansible` user's networks; on busquets the transition gateways, a DHCP network for `192.168.10.0/24` and fixed leases for the JetKVMs |
| `playbooks/mikrotik-update.yml` | RouterOS and RouterBOARD firmware to `routeros_version`, over SSH; switches first, one at a time, the router last |

```bash
ansible-playbook ansible/playbooks/check.yml
ansible-playbook ansible/playbooks/dns.yml --check   # dry run: what would change
ansible-playbook ansible/playbooks/dns.yml
ansible-playbook ansible/playbooks/mikrotik-certs.yml -e acme_staging=true   # test with the staging CA
ansible-playbook ansible/playbooks/jetkvm-certs.yml
ansible-playbook ansible/playbooks/mikrotik-certs.yml
ansible-playbook ansible/playbooks/nas-certs.yml
ansible-playbook ansible/playbooks/mikrotik-update.yml --check   # which device would go to which version
ansible-playbook ansible/playbooks/proxmox.yml --check --diff   # what would change on the nodes
ansible-playbook ansible/playbooks/proxmox-update.yml --check   # does a node have updates?
ansible-playbook ansible/playbooks/adguard.yml --check   # what would change on PiG
ansible-playbook ansible/playbooks/pig.yml --check --diff
```
