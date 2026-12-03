# Bootstrap

talos-operator manages `pep` from a Kubernetes cluster, and `pep` can't be
that cluster before it exists. So the operator starts out in a throwaway
[kind](https://kind.sigs.k8s.io/) cluster on the laptop, `talos-bootstrap`,
starts `pep`, and later moves into `pep` itself.

| File | What |
| --- | --- |
| [create-kind-cluster.sh](create-kind-cluster.sh) | Creates `talos-bootstrap` |
| [install-operator.sh](install-operator.sh) | Installs or updates the operator from [talos-operator/](talos-operator/), into `talos-bootstrap` or another cluster |
| [talos-operator/](talos-operator/) | The operator's chart: its upstream chart as a dependency (version pinned in `Chart.yaml` and `Chart.lock`), our values in `values.yaml` |
| `bootstrap.kubeconfig` | Written by `create-kind-cluster.sh`: the kind cluster's kubeconfig (not in Git) |

The kind cluster's kubeconfig goes to `bootstrap.kubeconfig` here, not into
`~/.kube/config`, so no other cluster's context is ever the target by
accident.

## First start

Before: the fixed leases from `mikrotik.yml`, the nodes in maintenance mode,
the ISO unmounted ([../../README.md](../../README.md#the-iso-on-the-jetkvms)).

From this folder, in the dev shell:

```bash
# A throwaway cluster in Docker, and the operator in it
./create-kind-cluster.sh
export KUBECONFIG=$PWD/bootstrap.kubeconfig
./install-operator.sh

# The cluster: the operator installs the nodes, waits for them, bootstraps etcd
kubectl apply -f ../pep.yaml
kubectl -n talos-operator get taloscontrolplane,talosmachine --watch   # until pep is Ready
kubectl -n talos-operator describe talosmachine                        # events per node
kubectl -n talos-operator logs deploy/talos-operator -c talos-operator -f
```

Each node goes from `Installing` to `Available`, then `pep` through
`Bootstrapped` to `Ready`, about a minute before the nodes are `Ready` in
Kubernetes. Until then kube-proxy and Flannel can show
`CreateContainerConfigError` ("services have not yet been read at least
once"), which passes on its own.

Then back up the PKI right away and set up access
([../README.md](../README.md)):

```bash
../backup-state.sh   # ../pep-state.sops.yaml, then commit it
../get-configs.sh    # ~/.kube/configs/homelab/pep.yaml, ~/.talos/configs/homelab/pep.yaml
```

`talos-bootstrap` has to keep running until the operator has moved
into `pep`: without it, nobody looks after `pep`. The nodes keep running
without it, though; it's only needed for changes.

## Moving the operator into pep

Comes with Argo CD, whose setup is still open. The steps, tried with two
throwaway clusters (the PKI carried over unchanged), not yet with the real
nodes:

1. A fresh backup (`../backup-state.sh`), then stop the operator in
   `talos-bootstrap`; two operators must never act at once:
   `kubectl -n talos-operator scale deployment talos-operator --replicas 0`.
2. Install the operator in `pep`:
   `./install-operator.sh ~/.kube/configs/homelab/pep.yaml`.
3. The state first, then the cluster:
   `sops decrypt ../pep-state.sops.yaml | kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml apply -f -`,
   then `kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml apply -f ../pep.yaml`.
   The operator takes the PKI from the Secret and picks the nodes up as they
   are.
4. `kind delete cluster --name talos-bootstrap --kubeconfig bootstrap.kubeconfig`.
   Delete the whole cluster, not the `pep` resource in it.

## Starting over

While the operator still runs in `talos-bootstrap`:

```bash
# The operator first, so it doesn't fight the reset
kind delete cluster --name talos-bootstrap --kubeconfig bootstrap.kubeconfig
# The nodes back to maintenance mode: only STATE and EPHEMERAL, so the
# installed Talos boots into maintenance mode, no ISO needed
TALOSCONFIG=~/.talos/configs/homelab/pep.yaml talosctl -n 192.168.60.11,192.168.60.12,192.168.60.13 reset \
  --graceful=false --reboot --system-labels-to-wipe STATE --system-labels-to-wipe EPHEMERAL
rm ../pep-state.sops.yaml   # the old PKI; the next start creates a new one
```

Then the first start again. Not `kubectl delete -f ../pep.yaml`: while the
operator waits for nodes it never gets to the deletion, and with
`deletionPolicy: reset` it would wipe the whole disk, so the nodes would need
the ISO again.
