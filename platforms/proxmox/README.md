# Proxmox VE

One of the platforms that can run on M5-01..03 (see
[../../hardware](../../hardware/README.md)). It is not permanent: the nodes get
reinstalled with other platforms (e.g. Talos, Cozystack) and back. So
everything is set up from this repo, and a reinstall is repeatable.

## Decisions

| What          | Decision                                                                      |
| ------------- | ----------------------------------------------------------------------------- |
| Version       | Proxmox VE 9.x                                                                |
| Hostnames     | `m5-01.lab.christianhuth.dev`, `m5-02...`, `m5-03...`                         |
| Cluster name  | `lab`                                                                         |
| Boot disk     | the 1 TB NVMe, ZFS on a single disk. The installer leaves the 2 TB NVMe alone |
| NIC names     | pinned by the installer: `nic0`, `nic1`                                       |
| Installation  | Proxmox's automated installer: one answer file per node, built into an ISO and mounted through the node's JetKVM |
| Configuration | Ansible: hosts, cluster, Ceph, certificates and the DNS records at Cloudflare |

### Network

| Node  | nic0 (`vmbr0`): VLAN 60 untagged | nic1: VLAN 61    |
| ----- | -------------------------------- | ---------------- |
| m5-01 | 192.168.60.11/24                 | 192.168.61.11/24 |
| m5-02 | 192.168.60.12/24                 | 192.168.61.12/24 |
| m5-03 | 192.168.60.13/24                 | 192.168.61.13/24 |

- nic0 is the port cabled to xavi ether1/3/5, nic1 the one on ether2/4/6.
- nic0: gateway 192.168.60.1. DNS is PiG, today at 192.168.0.53, later
  192.168.20.53; Ansible sets it. nic1 has no gateway.
- VMs go into VLAN 62, tagged on `vmbr0`.
- Corosync: link0 over VLAN 60 (preferred), link1 over VLAN 61 as the
  fallback. So Ceph's traffic on nic1 doesn't delay corosync.

See [../../network/ip-plan](../../network/ip-plan/README.md) for the whole
address plan, including how this works before the VLANs exist.

### Storage

- **Ceph on the 2 TB NVMe:** one OSD per node, pool size 3 / min_size 2. That
  is about 2 TB usable, minus the headroom Ceph needs.
- Ceph public and cluster network: `192.168.61.0/24` (nic1, VLAN 61). All three
  nodes are on xavi, so Ceph traffic never crosses the link between the
  switches.
- The ZFS boot disk (`local-zfs`) is for anything that doesn't need to move
  between nodes.

## Installation

### SSH key for root (once)

root logs in with a key of its own for the homelab, kept on the YubiKey as a
resident FIDO2 key, so every laptop can fetch it from the stick:

```bash
ssh-keygen -t ed25519-sk -O resident -O application=ssh:homelab -C homelab-admin -f ~/.ssh/homelab
```

It asks for the YubiKey's FIDO2 PIN (not the PIV PIN that SOPS uses) and a
touch. Every login then needs a touch, no PIN. The public part
(`~/.ssh/homelab.pub`) goes into `proxmox_root_ssh_keys` in
[ansible/inventory/group_vars/proxmox.yml](../../ansible/inventory/group_vars/proxmox.yml).
On another laptop, `cd ~/.ssh && ssh-keygen -K` fetches the key from the stick.

### Installing a node

1. `ansible-playbook ansible/playbooks/proxmox-isos.yml` builds one ISO per
   node in `platforms/proxmox/isos/` (not in git): Proxmox VE's ISO plus an
   answer file with the node's name, addresses, disk and NIC names. Check
   only the answer files with `--skip-tags iso`.
2. Mount the node's ISO through its JetKVM and boot from it (boot menu). The
   installation runs without any input and restarts the node.
3. Unmount the ISO. The BIOS boots from the 1 TB disk first, so a mounted ISO
   doesn't cause a reinstall loop, but there's no reason to keep it.

## Before installing (BIOS, on every node)

- SVM (AMD-V) on, IOMMU on
- Restore on AC power loss: *power on* (needed for the JetKVM DC extension)
- Boot from the 1 TB NVMe
