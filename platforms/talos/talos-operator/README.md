# talos-operator

[talos-operator](https://github.com/alperencelik/talos-operator) keeps
`pep`, the root cluster on the nodes, on [pep.yaml](pep.yaml): it installs the
nodes, rolls out config changes and Talos and Kubernetes upgrades, and undoes
changes made on a node by hand. What it can and can't do:
[../README.md](../README.md#talos-operator).

| File | What |
| --- | --- |
| [pep.yaml](pep.yaml) | The cluster: one `TalosControlPlane` with the nodes |
| [get-configs.sh](get-configs.sh) | Writes pep's kubeconfig and talosconfig ([Access](#access)) |
| [backup-state.sh](backup-state.sh) | Saves the operator's state Secret to `pep-state.sops.yaml` ([Backing up the PKI](#backing-up-the-pki)) |
| `pep-state.sops.yaml` | After the first start: the operator's state Secret with the Talos PKI, SOPS-encrypted |
| [bootstrap/](bootstrap/README.md) | Starting `pep` from a throwaway kind cluster on the laptop (the operator's chart included), moving the operator into `pep`, starting over |

The operator runs in a Kubernetes cluster and manages `pep` from there: for
now the kind cluster `talos-bootstrap` on the laptop
([bootstrap/](bootstrap/README.md)), later `pep` itself. Both scripts read
from `talos-bootstrap` by default, or from the cluster whose kubeconfig they
get as their argument. The `kubectl -n talos-operator` commands below talk to
that cluster too; for `talos-bootstrap`, run
`export KUBECONFIG=$PWD/bootstrap/bootstrap.kubeconfig` first. All of them run
from this folder, in the dev shell.

## Access

Once `pep` is `Ready`: its kubeconfig and talosconfig, one file per cluster,
overwritten on a rebuild. Both hold keys, so only you can read them.

```bash
./get-configs.sh   # ~/.kube/configs/homelab/pep.yaml, ~/.talos/configs/homelab/pep.yaml
export TALOSCONFIG=~/.talos/configs/homelab/pep.yaml
talosctl -n 192.168.60.11 health
kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml get nodes -o wide   # or through kubeswitch

# The operator's web UI (on while trying it out; no login, so never expose it)
kubectl -n talos-operator port-forward svc/talos-operator-ui 8082   # http://localhost:8082
```

The talosconfig gets its own file, like the kubeconfigs under
`~/.kube/configs`, rather than a context in talosctl's default
`~/.talos/config`: `talosctl config merge` renames an incoming context whose
name exists, and `talosctl config remove` won't remove the current one, so
after a rebuild the new `pep` would land next to the old one as `pep-1`.
`TALOSCONFIG` (or `--talosconfig`) picks the file. The operator's talosconfig
names no endpoints; `get-configs.sh` adds the nodes' own addresses from
`pep.yaml` (not the VIP, which depends on etcd).

## Backing up the PKI

The operator creates the Talos PKI itself and keeps it in the Secret
`pep-state`, in the cluster it runs in. Without it nobody can reach the
nodes' Talos API or move the operator. So right after the first start, into
the repo, encrypted, then commit it:

```bash
./backup-state.sh   # pep-state.sops.yaml
```

The PKI in it never changes; the rest of the Secret is the operator's last
known state. Run it again after upgrades, so a restore starts from a recent
one. Every run encrypts anew, so the file changes even when the Secret
didn't.

Talos access without the operator, from the backup:

```bash
tmp=$(mktemp -d) \
  && sops decrypt --extract '["data"]["secretBundle"]' pep-state.sops.yaml | base64 -d > "$tmp/secrets.yaml" \
  && (umask 077; talosctl gen config pep https://pep.lab.christianhuth.dev:6443 --with-secrets "$tmp/secrets.yaml" \
       --output-types talosconfig -o ~/.talos/configs/homelab/pep.yaml --force); rm -rf "$tmp"
export TALOSCONFIG=~/.talos/configs/homelab/pep.yaml
talosctl config endpoint 192.168.60.11 192.168.60.12 192.168.60.13
```

While the operator runs, it undoes changes made with `talosctl` within 3
minutes. To repair something by hand, switch it off per node first, and on
again afterwards (the mode on `pep` itself doesn't reach the nodes):

```bash
kubectl -n talos-operator annotate talosmachine --all talos.alperen.cloud/reconcile-mode=disable
kubectl -n talos-operator annotate talosmachine --all talos.alperen.cloud/reconcile-mode-
```

## Changes

Change [pep.yaml](pep.yaml), then `kubectl apply -f pep.yaml` (later: Argo CD).

- **Talos upgrade:** raise `version`. One node at a time, each with a health
  check. Needs all three control planes up: with only two, etcd has no
  quorum while one reboots.
- **Kubernetes upgrade:** raise `kubeVersion`. A Job runs Talos' own
  `upgrade-k8s`.
- **New extensions** (a new schematic, so a new `image`): installed with the
  next Talos upgrade only. Sooner: `talosctl upgrade --image …` node by node.
- **Another node:** add it under `machines` in [pep.yaml](pep.yaml), boot it
  into maintenance mode, apply; the operator installs it and it joins.
- **Config changes** reach all nodes at once. Preview them first (not tried
  yet): with the nodes in `dryrun` mode each node reports what it would
  change, and nothing changes.

  ```bash
  kubectl -n talos-operator annotate talosmachine --all talos.alperen.cloud/reconcile-mode=dryrun
  kubectl apply -f pep.yaml
  kubectl -n talos-operator get events --field-selector reason=DryRun
  # Roll it out: the next drift check (within 3 minutes) applies it
  kubectl -n talos-operator annotate talosmachine --all talos.alperen.cloud/reconcile-mode-
  ```

## Findings so far

- **One replica only.** The Helm chart doesn't pass `--leader-elect`, and has
  no way to add arguments; several replicas would all act at once. Needs a
  change upstream before the operator can run three times.
- **The talosconfig** is in the Secret `pep-talosconfig` under the key
  `pep.talosconfig`, not in a ConfigMap as the operator's docs say, and names
  no endpoints; `talosctl config endpoint` adds them (Access above).
- **`Ready` comes early:** `pep` turns `Ready` about a minute before the
  nodes do in Kubernetes.
- **Pod Security:** the operator removes Talos' default Pod Security setup
  (enforce `baseline`); [pep.yaml](pep.yaml) puts it back.
- **Install disk:** without `installDisk` the operator picks a disk itself.
  On the first start it picked `/dev/dm-0`: Proxmox' old Ceph volume on the
  Kioxia, whose LVM Talos had brought up. The `diskSelector` in
  [pep.yaml](pep.yaml) won over that, so Talos went onto the AirDisk, which
  was `nvme0n1` in maintenance mode and `nvme1n1` after the install.
- **Talos 1.14 on real nodes** wasn't tested by the operator's own 1.14 change
  ([#76](https://github.com/alperencelik/talos-operator/pull/76)); the move
  to Talos' multi-document format is planned in
  [#78](https://github.com/alperencelik/talos-operator/issues/78), without a
  date. Then [pep.yaml](pep.yaml) needs rewriting.
