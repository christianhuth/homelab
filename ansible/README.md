# Ansible

Ansible sets up the platform layer of the homelab: the MikroTiks, the DNS
records at Cloudflare and whatever platform runs on the nodes (for now
Proxmox). Everything above that layer is meant to run on Kubernetes.

## Setup

1. `direnv allow` in the repo. The dev shell (`../flake.nix`) brings
   ansible-core with the Python libraries the modules need (librouteros),
   sops and age-plugin-yubikey. It also sets `ANSIBLE_CONFIG`, so
   [ansible.cfg](ansible.cfg) applies from any directory.
2. The collections from [requirements.yml](requirements.yml) install
   themselves: the dev shell reinstalls them into `collections/` (not in git)
   whenever `requirements.yml` changed since the last install. To change a
   collection or its version, edit `requirements.yml` only.
3. Plug in the YubiKey. Every run decrypts the secrets once and asks for its
   PIN (see [../security/SOPS.md](../security/SOPS.md)).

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

## Layout

| Path                                          | What                                                           |
| --------------------------------------------- | -------------------------------------------------------------- |
| `ansible.cfg`                                 | inventory, local collections, the SOPS vars plugin             |
| `requirements.yml`                            | collections, pinned                                            |
| `inventory/hosts.yml`                         | every device, grouped: `mikrotik` (`routers`, `switches`), `services`, `nodes`, plus one group for the platform on the nodes (`proxmox`) |
| `inventory/group_vars/all/vars.yml`           | Cloudflare zone, lab domain, DNS server                        |
| `inventory/group_vars/all/network.yml`        | the IP plan as data: VLANs and WireGuard networks              |
| `inventory/group_vars/all/secrets.sops.yaml`  | secrets, encrypted (`sops edit ...`)                           |
| `inventory/group_vars/all/acme.sops.yaml`     | Let's Encrypt account key, encrypted                           |
| `inventory/group_vars/mikrotik.yml`           | how Ansible reaches the MikroTiks (SSH and API), admin networks, services |
| `inventory/host_vars/busquets.yml`            | busquets' transition gateways and DHCP networks                |
| `playbooks/`                                  | one playbook per job                                           |

## Secrets

| Name                        | What                                                                          |
| --------------------------- | ----------------------------------------------------------------------------- |
| `cloudflare_api_token`      | Cloudflare API token, template "Edit zone DNS", zone `christianhuth.dev` only |
| `proxmox_root_password`     | root on the Proxmox nodes                                                     |
| `routeros_ansible_passwords` | the `ansible` user on the MikroTiks, one password per device: `{busquets: ..., xavi: ..., kroos: ...}` |
| `acme_account_key` (in `acme.sops.yaml`) | Let's Encrypt account key, generated once |

## Playbooks

| Playbook              | What                                                   |
| --------------------- | ------------------------------------------------------ |
| `playbooks/check.yml` | can Ansible decrypt the secrets, and are they all set? |
| `playbooks/dns.yml`   | A records `<name>.lab.christianhuth.dev` at Cloudflare for every device with an address; removes stale ones under `lab` |
| `playbooks/mikrotik-certs.yml` | Let's Encrypt certificates for the MikroTiks (DNS-01 at Cloudflare, upload over SSH), for WebFig and the API; renews 30 days before expiry |
| `playbooks/mikrotik.yml` | over the API: identity, IPv6 off, services, the `ansible` user's networks; on busquets the transition gateways, a DHCP network for `192.168.10.0/24` and fixed leases for the JetKVMs |
| `playbooks/mikrotik-update.yml` | RouterOS and RouterBOARD firmware to `routeros_version`, over SSH; switches first, one at a time, the router last |

```bash
ansible-playbook ansible/playbooks/check.yml
ansible-playbook ansible/playbooks/dns.yml --check   # dry run: what would change
ansible-playbook ansible/playbooks/dns.yml
ansible-playbook ansible/playbooks/mikrotik-certs.yml -e acme_staging=true   # test with the staging CA
ansible-playbook ansible/playbooks/mikrotik-certs.yml
ansible-playbook ansible/playbooks/mikrotik-update.yml --check   # which device would go to which version
```
