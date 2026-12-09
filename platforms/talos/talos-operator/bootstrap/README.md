# Bootstrap

talos-operator runs on `pep`, but `pep` can't run it before it exists. So
for `pep`'s first start, and for a rebuild, the operator starts out in a
throwaway [kind](https://kind.sigs.k8s.io/) cluster on the laptop,
`talos-bootstrap`, starts `pep`, and then hands over to the operator Argo CD
runs on `pep`.

| File | What |
| --- | --- |
| [create-kind-cluster.sh](create-kind-cluster.sh) | Creates `talos-bootstrap` |
| [install-operator.sh](install-operator.sh) | Installs the operator and `pep`'s `TalosControlPlane` from the same chart Argo CD uses on `pep` ([gitops/apps/hub/talos-operator/talos-operator](../../../../gitops/apps/hub/talos-operator/talos-operator/)) |
| [hand-over.sh](hand-over.sh) | Hands `pep` over to the operator Argo CD runs on `pep` (`prepare`, then `finish`) |
| `bootstrap.kubeconfig` | Written by `create-kind-cluster.sh`: the kind cluster's kubeconfig (not in Git) |

The kind cluster's kubeconfig goes to `bootstrap.kubeconfig` here, not into
`~/.kube/config`, so no other cluster's context is ever the target by
accident.

## First start

Before: the fixed leases from `mikrotik.yml`, the nodes in maintenance mode,
the ISO unmounted ([../../README.md](../../README.md#the-iso-on-the-jetkvms)).

From this folder, in the dev shell:

```bash
# A throwaway cluster in Docker, and the operator with pep in it: the
# operator installs the nodes, waits for them, bootstraps etcd
./create-kind-cluster.sh
export KUBECONFIG=$PWD/bootstrap.kubeconfig
./install-operator.sh
kubectl -n talos-operator get taloscontrolplane,talosmachine --watch   # until pep is Ready
kubectl -n talos-operator describe talosmachine                        # events per node
kubectl -n talos-operator logs deploy/talos-operator -c talos-operator -f
```

Each node goes from `Installing` to `Available`, then `pep` through
`Bootstrapped` to `Ready`, about a minute before the nodes are `Ready` in
Kubernetes. Until then kube-proxy and Flannel can show
`CreateContainerConfigError` ("services have not yet been read at least
once"), which passes on its own.

Then set up access ([../README.md](../README.md)):

```bash
../get-configs.sh    # ~/.kube/configs/homelab/pep.yaml, ~/.talos/configs/homelab/pep.yaml
```

## Handing over to pep

Argo CD on `pep` runs the operator from the same chart, and takes `pep` over
as it is when it finds the state Secret already there:

```bash
./hand-over.sh prepare
```

It saves the operator's state from kind into
`gitops/bootstrap/pep/backups/pep-state.sops.yaml`, stops the operator in
kind (two operators must never act at once), and puts the state on `pep`,
checking that `pep` now holds the same PKI. Then:

1. Commit and push the backup.
2. On a `pep` without Argo CD yet: `gitops/bootstrap/pep/install.sh`
   ([gitops](../../../../gitops/README.md#starting-on-pep)). Where Argo CD
   already runs, the push is enough. Argo CD starts the operator with `pep`
   (`talos-operator-pep`); it finds the PKI in the Secret and picks the
   nodes up as they are.
3. Once `talos-operator-pep` is `Synced` and `Healthy`:

   ```bash
   ./hand-over.sh finish
   ```

   It checks that `pep` is `Ready`, every node `Available` and the operator
   on the backup's PKI, and only then deletes `talos-bootstrap`. Until then,
   `kubectl --kubeconfig bootstrap.kubeconfig -n talos-operator scale deployment talos-operator --replicas 1`
   brings the operator in kind back.

## Starting over

```bash
# The nodes back to maintenance mode: only STATE and EPHEMERAL, so the
# installed Talos boots into maintenance mode, no ISO needed. Takes pep down
# with everything on it, the operator and Argo CD included.
talosctl -n 192.168.60.11,192.168.60.12,192.168.60.13 reset \
  --graceful=false --reboot --system-labels-to-wipe STATE --system-labels-to-wipe EPHEMERAL
```

Then the first start again: it creates a new PKI, so its backup replaces the
old `gitops/bootstrap/pep/backups/pep-state.sops.yaml` before the handover. Not by
deleting `pep`'s `TalosControlPlane`: Argo CD never prunes it, and while the
operator waits for nodes it never gets to the deletion anyway.
