# Talos

A Talos Linux cluster on M5-01..03, in place of Proxmox VE. Proxmox is paused,
not gone: [../proxmox](../proxmox/README.md) rebuilds it from the repo.

**Status: experiment.** The same cluster is described three times, once per
tool that manages Talos' machine configuration from Git. Each one gets tried
on the real nodes; one stays, the other two go:

| Folder | Tool | In short |
| --- | --- | --- |
| [topf/](topf/README.md) | [topf](https://github.com/postfinance/topf) (PostFinance) | `topf.yaml` plus patch files per layer, Go templates, SOPS built in, apply/upgrade/reset built in |
| [talstomize/](talstomize/README.md) | [talstomize](https://github.com/mirceanton/talstomize) | like kustomize: one file, patches in layers, no templating; applies through `talosctl` |
| [talm/](talm/README.md) | [talm](https://github.com/cozystack/talm) (Cozystack) | like Helm: chart, templates, values; reads disks and NICs off the nodes; own age key, not SOPS |

Whichever stays runs the Talos layer on its own: configuration, upgrades and
resets all go through it. Argo CD or Flux only take over above Kubernetes.

## The cluster

The same in every folder, so the tools can be compared on equal terms.

| What | Value |
| --- | --- |
| Talos / Kubernetes | 1.14.7 / 1.37.1 |
| Name | `lab` |
| API endpoint | `https://192.168.60.10:6443`, Talos' Layer 2 VIP on nic0, held by one control plane at a time. For kubectl and other clients of the Kubernetes API; `talosctl` uses the nodes' own addresses, since the VIP depends on etcd |
| Nodes | m5-01..03 at 192.168.60.11..13, all three control planes, running workloads too |
| nic0 | by MAC (`LinkAliasConfig`), DHCP: a fixed lease from busquets. PXE and maintenance mode use the same address |
| nic1 | by MAC, 192.168.61.11..13/24, the storage network |
| Kubelet, etcd | on 192.168.60.0/24, so they don't drift onto the storage network |
| Install disk | the 1 TB AirDisk, by model (`disk.model.startsWith("AirDisk")`), wiped on install |
| 2 TB Kioxia | left alone, for Rook-Ceph later |
| Pods / services | 10.210.0.0/16 / 10.211.0.0/16 (cluster 1 in [../../network/kubernetes](../../network/kubernetes/README.md)) |
| CNI | Flannel, Talos' default, while learning Talos (see Order below) |
| Image | [schematic.yaml](schematic.yaml): Talos plus `amd-ucode` and `realtek-firmware`, schematic ID `806aea9f1e36329539432941306303f3e1ccb881975d1d095797bc082e1051c3`. Installer: `factory.talos.dev/metal-installer/806aea9f…:v1.14.7` |

## Order

1. **Learn Talos and pick the tool**, with Flannel.
2. **Pick the CNI**, with the cluster's later role in mind: the management
   ("mother") cluster for Cluster API clusters, where Cilium alone is known to
   have rough edges. Swapping the CNI of a running cluster means rewiring
   every node's pod network and restarting every pod, so instead the cluster
   gets rebuilt with the new CNI, which Talos makes cheap.
3. **Rook-Ceph** on the Kioxias. Only now: a rebuild wipes it too.
   Possibly before that: **kube-vip** instead of Talos' VIP. Talos' VIP only
   moves when etcd or the kube-apiserver pod stops; kube-vip's leader
   election runs over the Kubernetes API, so a node whose API path is broken
   loses the VIP, and it can balance the API across all three nodes. It
   would run as a DaemonSet reaching the API through KubePrism, with
   `Layer2VIPConfig` removed.
4. **Cluster API.**

## Before the first try

Still open:

- **busquets:** a DHCP network 192.168.60.0/24 with fixed leases for the
  nodes' nic0 MACs (`mikrotik.yml`, like the JetKVMs' leases).
- **Booting into maintenance mode:** PXE with Sidero's
  [booter](https://github.com/siderolabs/booter), or the ISO for the
  schematic through the JetKVM:
  `https://factory.talos.dev/image/806aea9f1e36329539432941306303f3e1ccb881975d1d095797bc082e1051c3/v1.14.7/metal-amd64.iso`.
- **BIOS** for PXE: network boot on, boot order disk first, then network.
- **The disks still carry Proxmox.** The AirDisk gets wiped by the install
  (`wipe: true`); the Kioxia still holds Proxmox' Ceph OSD, to be wiped before
  Rook-Ceph.

## Trying a tool

1. All three nodes boot into maintenance mode (Talos without a configuration).
2. Follow the tool's README: secrets, apply, bootstrap, kubeconfig.
3. Look around (list below), then reset the nodes to maintenance mode for the
   next tool. Each tool has its own secrets, so each try is a new cluster.
   Reset only STATE and EPHEMERAL (the tools' READMEs show how): the
   installed Talos then boots straight into maintenance mode, so the ISO or
   PXE is only needed for the very first boot.

What to look at:

- How readable is the configuration, how reviewable is a change?
- How does a change roll out (`--dry-run`, diff, reboot or not)?
- How does an upgrade of Talos and of Kubernetes go?
- Secrets: SOPS with the YubiKey, or a key of its own?
- What has to be on the laptop besides the tool?
- How does the tool cope with a node that needs a reinstall?
