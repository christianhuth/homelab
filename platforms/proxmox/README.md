# Proxmox VE

One of the platforms that can run on M5-01..03 (see
[../../hardware](../../hardware/README.md)). It is not permanent: the nodes get
reinstalled with other platforms (e.g. Talos, Cozystack) and back. So
everything is set up from this repo, and a reinstall is repeatable.

## Decisions

| What          | Decision                                                                                                         |
| ------------- | ---------------------------------------------------------------------------------------------------------------- |
| Version       | Proxmox VE 9.x                                                                                                   |
| Hostnames     | `m5-01.lab.christianhuth.dev`, `m5-02...`, `m5-03...`                                                            |
| Cluster name  | `lab`                                                                                                            |
| Boot disk     | the 1 TB NVMe, ZFS on a single disk. The installer leaves the 2 TB NVMe alone                                    |
| NIC names     | pinned by the installer: `nic0`, `nic1`                                                                          |
| Installation  | Proxmox's automated installer: one answer file per node, built into an ISO and mounted through the node's JetKVM |
| Configuration | Ansible: hosts, cluster, Ceph, certificates and the DNS records at Cloudflare                                    |
| Web UI        | port 443 as well as 8006: an nftables rule redirects 443 to pveproxy, whose port can't be changed                |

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
resident FIDO2 key that signs without a touch:

```bash
ssh-keygen -t ed25519-sk -O resident -O no-touch-required \
  -O application=ssh:homelab -O user=homelab-admin -C homelab-admin -f ~/.ssh/homelab
```

It asks for the YubiKey's FIDO2 PIN (not the PIV PIN that SOPS uses) and a
touch, this once; logins need neither. `-O user=` keeps the key apart from an
older one under `ssh:homelab`, which the YubiKey would otherwise overwrite.

The public part (`~/.ssh/homelab.pub`) goes into `proxmox_root_ssh_keys` in
[ansible/inventory/group_vars/proxmox.yml](../../ansible/inventory/group_vars/proxmox.yml),
with `no-touch-required` in front. sshd only accepts a signature without a
touch when the key's line in `authorized_keys` carries that option.

The price of no touch: while the YubiKey is plugged in, anything running as
your user on the laptop can log in to the nodes as root, unnoticed. The SOPS
key on the same stick is no different: it needs neither PIN nor touch (see
[../../security/SOPS.md](../../security/SOPS.md#no-pin-no-touch)). The key
still can't be copied off the stick.

**On another laptop**, copy `~/.ssh/homelab` and `~/.ssh/homelab.pub` over.
Fetching the key from the stick works too (`cd ~/.ssh && ssh-keygen -K`, with
the FIDO2 PIN), but OpenSSH marks a fetched key as needing a touch, so that
laptop asks for one on every login.

### Installing a node

1. `ansible-playbook ansible/playbooks/proxmox-isos.yml` builds one ISO per
   node in `platforms/proxmox/isos/` (not in git): Proxmox VE's ISO plus an
   answer file with the node's name, addresses, disk and NIC names. Check
   only the answer files with `--skip-tags iso`.
2. Mount the node's ISO through its JetKVM and boot from it (boot menu). The
   installation runs without any input and restarts the node.
3. Unmount the ISO. The BIOS boots from the 1 TB disk first, so a mounted ISO
   doesn't cause a reinstall loop, but there's no reason to keep it.

### Configuring the nodes

```bash
ansible-playbook ansible/playbooks/proxmox.yml --check --diff   # dry run
ansible-playbook ansible/playbooks/proxmox.yml
```

The role [ansible/roles/proxmox](../../ansible/roles/proxmox) logs in as root
with the homelab key. After a reinstall, remove the node's old host key first
(`ssh-keygen -R <address>`). So far it sets up:

- **root's SSH keys:** the ones in `proxmox_root_ssh_keys`; other keys with
  `homelab-admin` in their comment get removed, so a replaced key disappears
  without a reinstall.
- **Package repositories:** the free ones (`pve-no-subscription`, Ceph
  `no-subscription`) instead of the enterprise ones from the installer.
- **Network:** `/etc/network/interfaces` as a whole: `vmbr0` as the installer
  set it up, nic1 with the storage address. Changes made in the web UI get
  overwritten. Plus PiG as the DNS server, and IPv6 off on the nodes' own
  interfaces, as in the rest of the network, except the loopback (postfix
  listens on `::1`).
- **Web UI on port 443:** the table `inet webui-redirect`, loaded by
  `webui-redirect.service`. Both touch only that table; Debian's
  `nftables.service` stays off, because stopping it flushes every rule,
  Proxmox's firewall included.

- **Cluster `lab`:** m5-01 creates it, m5-02 and m5-03 join through
  Proxmox's API (like *Join Cluster* in the web UI) with root's password and
  m5-01's certificate fingerprint. Corosync link0 runs over nic0, link1 over
  nic1 as the fallback. The playbook works on one node at a time, so a node
  only joins once the one before it is in, and a broken change stops before
  it reaches the next node.

  Ansible only creates and joins. Taking a node out (e.g. before a
  reinstall) is by hand: `pvecm delnode <node>` on another node.

- **Let's Encrypt certificates:** through Proxmox's own ACME client and the
  DNS-01 challenge at Cloudflare (plugin `cloudflare`, the same token as the
  DNS records). Every node's certificate covers its three names, e.g.
  `m5-01`, `pve-01` and `pve` under `lab.christianhuth.dev`. Ansible sets up
  the account, the plugin and the names, and orders a certificate when a node
  serves none that validates. **Proxmox renews them itself**, 30 days before
  they expire (`pve-daily-update`), so they need no attention. The token sits
  on the nodes in plain text (`/etc/pve/priv/acme/plugins.cfg`) for that.
  Test with the staging CA first: `--tags acme -e acme_staging=true`.

- **Ceph:** one step per tag, in this order: `ceph-install` (Tentacle from
  the no-subscription repository), `ceph-init` (`/etc/pve/ceph.conf`, public
  and cluster network 192.168.61.0/24), `ceph-mon` (a monitor and a manager
  on every node), `ceph-osd` (one OSD per node on the disk whose model
  matches `proxmox_ceph_disk_model`, the 2 TB Kioxia; the kernel's NVMe
  numbering differs from node to node and boot to boot, so never by name),
  `ceph-pool` (`ceph-vms`, 3 copies, at least 2 for writes, PGs autoscaled,
  also a Proxmox storage for VM disks). Creating an OSD wipes the disk.

  ```bash
  ansible-playbook ansible/playbooks/proxmox.yml --tags ceph-install   # and so on
  ```

### Updating the nodes

```bash
ansible-playbook ansible/playbooks/proxmox-update.yml --check   # does a node have updates?
ansible-playbook ansible/playbooks/proxmox-update.yml
```

Every package to the newest version from the repositories (`apt
full-upgrade`), one node at a time. A node reboots only when it got a new
kernel; meanwhile Ceph keeps its data where it is (`noout`), and the next node
only starts once the cluster has quorum again and Ceph reports `HEALTH_OK`.
No automatic updates on the nodes: reboots in the cluster should come one at a
time, when someone is watching.

Keep the nodes updated, especially after a new Ceph release: the ISO's
Proxmox packages didn't accept the keys Ceph Tentacle creates (`aes256k`), so
the `ceph-vms` storage stayed inactive until the update.

## Before installing (BIOS, on every node)

- SVM (AMD-V) on, IOMMU on
- Restore on AC power loss: *power on* (needed for the JetKVM DC extension)
- Boot from the 1 TB NVMe
