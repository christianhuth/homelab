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

## Layout

| Path                                          | What                                                           |
| --------------------------------------------- | -------------------------------------------------------------- |
| `ansible.cfg`                                 | inventory, local collections, the SOPS vars plugin             |
| `requirements.yml`                            | collections, pinned                                            |
| `inventory/hosts.yml`                         | every device, grouped: `mikrotik` (`routers`, `switches`), `services`, `nodes`, plus one group for the platform on the nodes (`proxmox`) |
| `inventory/group_vars/all/vars.yml`           | zone, DNS server                                               |
| `inventory/group_vars/all/network.yml`        | the IP plan as data: VLANs and WireGuard networks              |
| `inventory/group_vars/all/secrets.sops.yaml`  | secrets, encrypted (`sops edit ...`)                           |
| `playbooks/`                                  | one playbook per job                                           |

## Secrets

| Name                        | What                                                       |
| --------------------------- | ---------------------------------------------------------- |
| `cloudflare_api_token`      | Cloudflare API token, template "Edit zone DNS", zone `christianhuth.de` only |
| `proxmox_root_password`     | root on the Proxmox nodes                                  |
| `routeros_ansible_password` | the `ansible` user on the MikroTiks                        |

## Playbooks

| Playbook             | What                                                   |
| -------------------- | ------------------------------------------------------ |
| `playbooks/check.yml` | can Ansible decrypt the secrets, and are they all set? |

```bash
ansible-playbook ansible/playbooks/check.yml
```
