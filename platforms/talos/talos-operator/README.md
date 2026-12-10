# talos-operator

[talos-operator](https://github.com/alperencelik/talos-operator) keeps
`pep`, the root cluster on the nodes, on its `TalosControlPlane`: it installs
the nodes, rolls out config changes and Talos and Kubernetes upgrades, and
undoes changes made on a node by hand. What it can and can't do:
[../README.md](../README.md#talos-operator).

It runs on `pep` itself, as the hub app `talos-operator-pep` of Argo CD
([../../../gitops](../../../gitops/README.md)): operator and
`TalosControlPlane` come from
[gitops/apps/hub/talos-operator/talos-operator](../../../gitops/apps/hub/talos-operator/talos-operator/),
`pep`'s in [templates/pep.yaml](../../../gitops/apps/hub/talos-operator/talos-operator/templates/pep.yaml).
Only `pep`'s first start, or a rebuild, runs it in a throwaway kind cluster
on the laptop first, `talos-bootstrap`: `pep` can't run the operator before
it exists. The scripts here do that, in the order of their numbers
([First start](#first-start)):

| Script | What |
| --- | --- |
| [00-create-kind-cluster.sh](00-create-kind-cluster.sh) | Creates `talos-bootstrap`; its kubeconfig goes to `bootstrap.kubeconfig` here (not in Git), not into `~/.kube/config` |
| [01-install-operator.sh](01-install-operator.sh) | Puts the operator and `pep`'s `TalosControlPlane` into it, from the chart Argo CD uses on `pep` |
| [02-get-configs.sh](02-get-configs.sh) | Writes `pep`'s kubeconfig and talosconfig ([Access](#access)) |
| [03-backup-state.sh](03-backup-state.sh) | Saves the operator's state, the Talos PKI with it, to `gitops/bootstrap/pep/backups/pep-state.sops.yaml` ([Backing up the PKI](#backing-up-the-pki)) |
| [04-migrate-operator.sh](04-migrate-operator.sh) | Stops the operator in kind and puts its state on `pep`, for the operator Argo CD runs there |
| [05-remove-kind-cluster.sh](05-remove-kind-cluster.sh) | Once the operator on `pep` took over: deletes `talos-bootstrap` and `bootstrap.kubeconfig` |

All of them read from the kind cluster; 02 and 03 take another kubeconfig as
their argument. Commands run from this folder, in the dev shell; `kubectl`
ones against `pep` (`~/.kube/configs/homelab/pep.yaml`, or through
kubeswitch).

## First start

Before: the fixed leases from `mikrotik.yml`, the nodes in maintenance mode,
the ISO unmounted ([../README.md](../README.md#the-iso-on-the-jetkvms)).

```bash
./00-create-kind-cluster.sh
./01-install-operator.sh       # the operator installs the nodes, waits for them, bootstraps etcd
export KUBECONFIG=$PWD/bootstrap.kubeconfig
kubectl -n talos-operator get taloscontrolplane,talosmachine --watch   # until pep is Ready
```

Each node goes from `Installing` to `Available`, then `pep` through
`Bootstrapped` to `Ready`, about a minute before the nodes are `Ready` in
Kubernetes. Until then kube-proxy and Flannel can show
`CreateContainerConfigError` ("services have not yet been read at least
once"), which passes on its own. Events per node:
`kubectl -n talos-operator describe talosmachine`.

Then hand `pep` over to the operator Argo CD runs on it:

```bash
unset KUBECONFIG
./02-get-configs.sh            # ~/.kube/configs/homelab/pep.yaml, ~/.talos/configs/homelab/pep.yaml
./03-backup-state.sh           # the PKI into the repo: commit and push it
./04-migrate-operator.sh       # stops the operator in kind, puts its state on pep
../../../gitops/bootstrap/pep/install.sh   # Argo CD, which starts the operator on pep
./05-remove-kind-cluster.sh    # once the operator there took pep over
```

04 first checks that the backup holds the PKI of the operator in kind, and
afterwards that `pep` does. The operator on `pep` then finds the state and
picks the nodes up as they are (`talos-operator-pep` `Synced` and
`Healthy`, every node `Available`, no reinstall); 05 checks exactly that
before it deletes anything. Until 05, the operator in kind comes back with
`kubectl --kubeconfig bootstrap.kubeconfig -n talos-operator scale deployment talos-operator --replicas 1`.

## Starting over

```bash
# The nodes back to maintenance mode: only STATE and EPHEMERAL, so the
# installed Talos boots into maintenance mode, no ISO needed. Takes pep down
# with everything on it, the operator and Argo CD included.
talosctl -n 192.168.60.11,192.168.60.12,192.168.60.13 reset \
  --graceful=false --reboot --system-labels-to-wipe STATE --system-labels-to-wipe EPHEMERAL
```

Then the first start again; its new PKI replaces the old backup in 03. Not
by deleting `pep`'s `TalosControlPlane`: Argo CD never prunes it, and while
the operator waits for nodes it never gets to the deletion anyway.

## Access

Once `pep` is `Ready` after its first start: its kubeconfig and
talosconfig, one file per cluster, overwritten on a rebuild. Both hold keys,
so only you can read them.

```bash
./02-get-configs.sh   # from the kind cluster: ~/.kube/configs/homelab/pep.yaml, ~/.talos/configs/homelab/pep.yaml
talosctl -n 192.168.60.11 health   # TALOSCONFIG comes from the dev shell
kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml get nodes -o wide

# The operator's web UI (on while trying it out; no login): once Argo CD runs
# it on pep, https://talos.pep.lab.christianhuth.dev from the home network;
# in kind, or without the Gateway:
kubectl -n talos-operator port-forward svc/talos-operator-ui 8082   # http://localhost:8082
```


The talosconfig gets its own file, like the kubeconfigs under
`~/.kube/configs`, rather than a context in talosctl's default
`~/.talos/config`: `talosctl config merge` renames an incoming context whose
name exists, and `talosctl config remove` won't remove the current one, so
after a rebuild the new `pep` would land next to the old one as `pep-1`.
The operator's talosconfig names no endpoints; `02-get-configs.sh` adds the
nodes' own addresses (not the VIP, which depends on etcd).

## Backing up the PKI

The operator creates the Talos PKI itself and keeps it in the Secret
`pep-state` in its namespace. Without it nobody can reach the nodes' Talos
API, and a new operator would create a new PKI. So right after the first
start, into the repo, encrypted, then commit it:

```bash
./03-backup-state.sh   # from the kind cluster: gitops/bootstrap/pep/backups/pep-state.sops.yaml
```

Once is enough; again only after a rebuild, which brings a new PKI. The PKI
never changes otherwise, and the rest of the Secret is the operator's last
known state, which it works out anew from `pep.yaml` (an older one costs at
most a run that changes nothing).

`pep`'s bootstrap (`gitops/bootstrap/pep/install.sh`) puts it back before Argo
CD starts the operator. It is no SealedSecret: the operator keeps writing to
the Secret, and Sealed Secrets would put the sealed version back every time.
Every run encrypts anew, so the file changes even when the Secret didn't.

## Renewing access

The client certificates in both files are valid for a year (the current ones
until 2027-12-03, [TODO.md](../../../TODO.md)). `02-get-configs.sh` doesn't
help then: the operator's Secrets hold the same certificates. New ones,
without the operator, also on another laptop: a talosconfig from the PKI's
backup, then a kubeconfig through Talos.

```bash
tmp=$(mktemp -d) \
  && sops decrypt --extract '["data"]["secretBundle"]' ../../../gitops/bootstrap/pep/backups/pep-state.sops.yaml | base64 -d > "$tmp/secrets.yaml" \
  && (umask 077; talosctl gen config pep https://pep.lab.christianhuth.dev:6443 --with-secrets "$tmp/secrets.yaml" \
       --output-types talosconfig -o ~/.talos/configs/homelab/pep.yaml --force); rm -rf "$tmp"
talosctl config endpoint 192.168.60.11 192.168.60.12 192.168.60.13
(umask 077; talosctl -n 192.168.60.11 kubeconfig ~/.kube/configs/homelab/pep.yaml --merge=false --force)
kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml config rename-context admin@pep pep
```

While the operator runs, it undoes changes made with `talosctl` within 3
minutes. To repair something by hand, switch it off per node first, and on
again afterwards (the mode on `pep` itself doesn't reach the nodes):

```bash
kubectl -n talos-operator annotate talosmachine --all talos.alperen.cloud/reconcile-mode=disable
kubectl -n talos-operator annotate talosmachine --all talos.alperen.cloud/reconcile-mode-
```

## Changes

A change to `pep` is a pull request against
[templates/pep.yaml](../../../gitops/apps/hub/talos-operator/talos-operator/templates/pep.yaml):
its diff comment shows the change to the `TalosControlPlane`; once merged,
Argo CD applies it and the operator rolls it out.

- **Talos upgrade:** raise `version`. One node at a time, each with a health
  check. Needs all three control planes up: with only two, etcd has no
  quorum while one reboots.
- **Kubernetes upgrade:** raise `kubeVersion`. A Job runs Talos' own
  `upgrade-k8s`.
- **New extensions** (a new schematic, so a new `image`): installed with the
  next Talos upgrade only. Sooner: `talosctl upgrade --image …` node by node.
- **Another node:** add it under `machines`, boot it into maintenance mode,
  merge; the operator installs it and it joins.
- **Config changes** reach all nodes at once. To see first what each node
  would change (not tried yet): switch the nodes to `dryrun` before merging;
  each node then reports its changes as events, and nothing changes until
  the mode goes again (the next drift check, within 3 minutes, applies it).

  ```bash
  kubectl -n talos-operator annotate talosmachine --all talos.alperen.cloud/reconcile-mode=dryrun
  # merge, wait for Argo CD
  kubectl -n talos-operator get events --field-selector reason=DryRun
  kubectl -n talos-operator annotate talosmachine --all talos.alperen.cloud/reconcile-mode-
  ```

## Findings so far

- **One replica only.** The Helm chart doesn't pass `--leader-elect`, and has
  no way to add arguments; several replicas would all act at once. Needs a
  change upstream before the operator can run three times.
- **The talosconfig** is in the Secret `pep-talosconfig` under the key
  `pep.talosconfig`, not in a ConfigMap as the operator's docs say, and names
  no endpoints; `02-get-configs.sh` adds them.
- **`Ready` comes early:** `pep` turns `Ready` about a minute before the
  nodes do in Kubernetes.
- **Pod Security:** the operator removes Talos' default Pod Security setup
  (enforce `baseline`); `pep.yaml` puts it back.
- **Install disk:** without `installDisk` the operator picks a disk itself.
  On the first start it picked `/dev/dm-0`: Proxmox' old Ceph volume on the
  Kioxia, whose LVM Talos had brought up. The `diskSelector` in `pep.yaml`
  won over that, so Talos went onto the AirDisk, which was `nvme0n1` in
  maintenance mode and `nvme1n1` after the install.
- **Talos 1.14 on real nodes** wasn't tested by the operator's own 1.14 change
  ([#76](https://github.com/alperencelik/talos-operator/pull/76)); the move
  to Talos' multi-document format is planned in
  [#78](https://github.com/alperencelik/talos-operator/issues/78), without a
  date. Then `pep.yaml` needs rewriting.
