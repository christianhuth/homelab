# talstomize

[talstomize](https://github.com/mirceanton/talstomize) renders every node's
machine configuration from [talstomize.yaml](talstomize.yaml), like kustomize:
the node's name as hostname, the installer image, then `patches` (every node),
`controlplanePatches`, and the node's own `patches`. No templating, so
per-node values (MACs, storage address) sit in `patches/<node>-network.yaml`.
`apply` and `diff` run `talosctl`; upgrades are `talosctl` too.

## Commands

From this folder, in the dev shell:

```bash
# Once: Talos' PKI and tokens, encrypted straight away (never plain in the repo)
tmp=$(mktemp -d) && talosctl gen secrets -o "$tmp/secrets.yaml" \
  && sops encrypt --filename-override talos-secrets.sops.yaml "$tmp/secrets.yaml" > talos-secrets.sops.yaml; rm -rf "$tmp"

talstomize build .              # renders and validates _out/<node>.yaml and _out/talosconfig
                                # (hold keys: _out/ is not in git)

# Nodes in maintenance mode: install and configure
talstomize apply -f . -- --insecure
export TALOSCONFIG=$PWD/_out/talosconfig
talosctl -n 192.168.60.11 -e 192.168.60.11 bootstrap      # etcd, once, on one node
# talosctl talks to the nodes' own addresses, not the VIP: the VIP depends on
# etcd, so it may be gone exactly when talosctl is needed to repair things.
talosctl -n 192.168.60.11 -e 192.168.60.11,192.168.60.12,192.168.60.13 kubeconfig .   # writes ./kubeconfig (not in git)
export KUBECONFIG=$PWD/kubeconfig
talosctl -n 192.168.60.11 -e 192.168.60.11,192.168.60.12,192.168.60.13 health
kubectl get nodes -o wide
```

Later:

```bash
talstomize diff -f .            # config, Talos version, extensions, Kubernetes version vs. the nodes; exit 1 on differences
talstomize apply -f .           # roll a change out
# Upgrade: raise talosVersion, then per node, one at a time
talosctl -n 192.168.60.11 -e 192.168.60.11,192.168.60.12,192.168.60.13 upgrade \
  --image factory.talos.dev/metal-installer/806aea9f1e36329539432941306303f3e1ccb881975d1d095797bc082e1051c3:v<version>
talosctl -n 192.168.60.11 -e 192.168.60.11,192.168.60.12,192.168.60.13 upgrade-k8s --to <version>

# All nodes back to maintenance mode
talosctl -n 192.168.60.11,192.168.60.12,192.168.60.13 -e 192.168.60.11 reset \
  --graceful=false --reboot --system-labels-to-wipe STATE --system-labels-to-wipe EPHEMERAL
```
