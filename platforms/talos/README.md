# Talos

A Talos Linux cluster on M5-01..03, in place of Proxmox VE. Proxmox is paused,
not gone: [../proxmox](../proxmox/README.md) rebuilds it from the repo.

**Status: experiment.** The same cluster is described four times, once per
tool that manages Talos' machine configuration from Git.
[talos-operator](#talos-operator) gets tried first on the real nodes: the
cluster declared as Kubernetes resources and kept in shape by an operator.
The three command-line tools stay as the fallback.

| Folder | Tool | In short |
| --- | --- | --- |
| [talos-operator/](talos-operator/README.md) | [talos-operator](https://github.com/alperencelik/talos-operator) | Kubernetes resources and an operator: install, config changes, Talos and Kubernetes upgrades, undoing changes made by hand |
| [topf/](topf/README.md) | [topf](https://github.com/postfinance/topf) (PostFinance) | `topf.yaml` plus patch files per layer, Go templates, SOPS built in, apply/upgrade/reset built in |
| [talstomize/](talstomize/README.md) | [talstomize](https://github.com/mirceanton/talstomize) | like kustomize: one file, patches in layers, no templating; applies through `talosctl` |
| [talm/](talm/README.md) | [talm](https://github.com/cozystack/talm) (Cozystack) | like Helm: chart, templates, values; reads disks and NICs off the nodes; own age key, not SOPS |

Whichever stays runs the Talos layer on its own: configuration, upgrades and
resets all go through it. With talos-operator, its resources come from Git
too (later through Argo CD); with a command-line tool, Argo CD or Flux only
take over above Kubernetes.

## The cluster

The same in every folder, so the tools can be compared on equal terms. The
command-line tools' folders still call it `lab` and use the VIP's address;
they follow when one of them is used.

| What | Value |
| --- | --- |
| Talos / Kubernetes | 1.14.7 / 1.37.1 |
| Name | `pep`, the root cluster: on the nodes themselves, later the management cluster for Cluster API |
| API endpoint | `https://pep.lab.christianhuth.dev:6443`, an A record for 192.168.60.10 (`clusters` in the Ansible inventory, `dns.yml`): Talos' Layer 2 VIP on nic0, held by one control plane at a time. For kubectl and other clients of the Kubernetes API; `talosctl` uses the nodes' own addresses, since the VIP depends on etcd |
| Nodes | m5-01..03 at 192.168.60.11..13, all three control planes, running workloads too |
| nic0 | by MAC (`LinkAliasConfig`), DHCP: a fixed lease from busquets. PXE and maintenance mode use the same address |
| nic1 | by MAC, 192.168.61.11..13/24, the storage network |
| Kubelet, etcd | on 192.168.60.0/24, so they don't drift onto the storage network |
| Install disk | the 1 TB AirDisk, by model (`disk.model.startsWith("AirDisk")`), wiped on install |
| 2 TB Kioxia | left alone, for Rook-Ceph later |
| Pods / services | 10.210.0.0/16 / 10.211.0.0/16 (cluster 1 in [../../network/kubernetes](../../network/kubernetes/README.md)) |
| CNI | Flannel, Talos' default, while learning Talos (see Order below) |
| Image | [schematic.yaml](schematic.yaml): Talos plus `amd-ucode` and `realtek-firmware`, schematic ID `806aea9f1e36329539432941306303f3e1ccb881975d1d095797bc082e1051c3`. Installer: `factory.talos.dev/metal-installer/806aea9f…:v1.14.7` |

## The image

[schematic.yaml](schematic.yaml) lists what goes into the nodes' Talos image
besides Talos itself: official system extensions only. Sidero's
[Image Factory](https://factory.talos.dev) builds installer images, ISOs and
PXE files from it on first request. Its ID is a hash of its content (comments
and formatting don't count), so the same file always gives the same ID.
Registering it returns that ID and is harmless to repeat (step 1 below).

After changing the file: register it, replace the old ID everywhere
(`grep -rn <old ID>`, e.g. `image` in talos-operator's `pep.yaml`), and roll
it out with a Talos upgrade. talos-operator upgrades only when the Talos
version changes ([below](#talos-operator)); topf and talstomize register the
file themselves. A new ISO is only needed for nodes that boot Talos for the
first time.

## The ISO on the JetKVMs

The nodes boot Talos for the first time (maintenance mode) from its ISO,
which their JetKVM presents as a CD-ROM. From this folder, in the dev shell:

1. **Let the Image Factory build the image.** Registering
   [schematic.yaml](schematic.yaml) returns its ID; the factory builds the ISO
   for that ID and a Talos version when it's first downloaded.

   ```bash
   id=$(curl -fsS -X POST --data-binary @schematic.yaml https://factory.talos.dev/schematics | jq -r .id)
   version=v1.14.7
   echo "$id"   # 806aea9f1e36… for the schematic.yaml of today
   ```

2. **Download the ISO** into `isos/` (not in Git), named after the Talos
   version and the start of the ID, so the JetKVMs show which image it is:

   ```bash
   mkdir -p isos
   curl -fL -o "isos/talos-$version-${id:0:8}.iso" \
     "https://factory.talos.dev/image/$id/$version/metal-amd64.iso"
   ```

3. **Upload and mount it on each JetKVM** (jk-01..03 for m5-01..03), in its
   web UI at `https://jk-0N.lab.christianhuth.dev`: *Virtual Media* →
   *JetKVM Storage Mount* → *Upload a new image*, pick the file, then select
   it and mount it as *CD/DVD*.
   - Reload the tab first if a `jetkvm` command ran against that JetKVM since
     the tab was opened: every call takes over the JetKVM's session, and the
     stale tab's upload then fails at once.
   - Not *URL Mount* with the Image Factory's link: the JetKVM fetches a
     mounted URL piece by piece as the firmware reads, and the Image Factory
     answers every request with a redirect (about 5 s) to a download link
     that expires after an hour, so the firmware gives up on the CD-ROM.
   - While Proxmox still runs on a node, it shows whether the node reads the
     CD-ROM properly; this has to finish within seconds:
     `ssh root@m5-0N.lab.christianhuth.dev 'dd if=/dev/sr0 of=/dev/null bs=1M count=64 iflag=direct'`

## Order

1. **Learn Talos and pick the tool**, with Flannel: talos-operator first,
   one of the command-line tools if it doesn't hold up.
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

- **busquets:** a DHCP network 192.168.60.0/24 with fixed leases for the
  nodes' nic0 MACs (`mikrotik.yml`, like the JetKVMs' leases). Done.
- **Booting into maintenance mode:** the ISO through the JetKVMs
  ([above](#the-iso-on-the-jetkvms)), or PXE with Sidero's
  [booter](https://github.com/siderolabs/booter).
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

## talos-operator

[talos-operator](https://github.com/alperencelik/talos-operator) (Apache 2.0,
one main maintainer, v0.8.0 in November 2026) does the job from inside
Kubernetes: `TalosCluster`, `TalosControlPlane`, `TalosWorker` and
`TalosMachine` resources, applied by Argo CD, and an operator that installs
the nodes, rolls Talos and Kubernetes upgrades out one node at a time, resets
nodes when their resource is deleted, and every 3 minutes puts back any change
made on a node behind its back. A `DryRun` mode reports what it would do
without doing it. How it's run here: [talos-operator/](talos-operator/README.md).

What makes it different from the three command-line tools:

- **Where it runs.** Its docs describe a separate management cluster, but
  nothing stops it from managing the cluster it runs in, as Cluster API does
  with a self-hosted management cluster. A node rebooting only moves the
  operator's pod (several replicas would need leader election, which its Helm
  chart doesn't turn on yet), and Talos upgrades go one node at a time. What
  it can't do from inside:
  - **Start or rebuild its own cluster.** That needs another way in: a
    cluster built by another tool and then imported, or a throwaway cluster
    on the laptop whose state Secret then moves over.
  - **Hold back config changes.** Only version upgrades go one node at a
    time; a change to `configPatches` or `additionalConfig` reaches all
    nodes at once. A broken network or etcd change takes the operator and
    Argo CD down with the cluster, and reverting it in Git does nothing.
  - **Be repaired without a key from outside.** The talosconfig and the PKI
    sit in Secrets inside the broken cluster, so a copy belongs outside it.
    While the operator still runs, it undoes repairs made with `talosctl`
    unless it is switched off first (`reconcile-mode: Disable`).

  The try: start the cluster from a throwaway cluster on the laptop, move the
  operator into the cluster itself, then go through an upgrade, a config
  change and a repair.
- **The nodes have to be in maintenance mode** when it first takes them
  (existing clusters can be imported). It finds them by address, which the
  fixed leases on nic0 provide.
- **It creates the Talos PKI itself** and keeps it in a Secret,
  `<name>-state`, in the cluster it runs in, not in this repo. That Secret
  needs a backup: here SOPS-encrypted in the repo (the operator's etcd backup
  could upload it to S3 instead).
- **A new installer image alone doesn't upgrade.** The operator upgrades a
  node only when its Talos version differs from `spec.version`; a new
  schematic (say, one more extension) at the same version only lands in the
  config and gets installed with the next version upgrade, or by hand with
  `talosctl upgrade`.
- **Deleting the resource resets the nodes** (`deletionPolicy: reset` is the
  default). With Argo CD pruning, removing the resource from Git would wipe
  the cluster, so `preserve` is a must.
- **Its configs use Talos 1.13's format** even on 1.14, because 1.14's
  documents clash with the old-style patches. The documents in the other
  folders don't carry over as they are: settings go into `configPatches` (old
  style) and standalone documents (`LinkAliasConfig`, `Layer2VIPConfig`, …)
  into `additionalConfig`. Per machine, only `image`, `configPatches` and
  `additionalConfig` can differ. Moving to the multi-document format is
  planned ([#78](https://github.com/alperencelik/talos-operator/issues/78),
  along with Talos 1.15), without a date.
