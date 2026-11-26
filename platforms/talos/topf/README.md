# topf

[topf](https://github.com/postfinance/topf) renders every node's machine
configuration from [topf.yaml](topf.yaml) and the patches next to it, and
talks to the nodes itself (Talos' Go libraries, no `talosctl` needed).

Patches, merged in this order, each folder in file name order:

| Folder | For |
| --- | --- |
| `all/` | every node: install disk, hostname, NICs, Kubernetes networks, kubelet's node IP |
| `control-plane/` | control planes: the VIP, etcd's network, workloads on control planes |
| `node/<host>/` | one node (none yet) |

`*.yaml.tpl` are Go templates; they see `topf.yaml`, e.g. `{{ .Node.Data.nic0_mac }}`.

## Commands

From this folder, in the dev shell:

```bash
topf secrets > /dev/null        # once: Talos' PKI and tokens into secrets.sops.yaml,
                                # SOPS-encrypted (rule in .sops.yaml). Prints them, hence > /dev/null
topf render -o /tmp/topf-lab    # optional: the machine configs, without touching a node
                                # (holds keys: not into the repo)

# Nodes in maintenance mode: install, configure, bootstrap etcd
topf apply --auto-bootstrap

topf talosconfig > talosconfig  # talosctl's client config (not in git)
topf kubeconfig > kubeconfig    # admin kubeconfig, valid for 12 hours (not in git)
export TALOSCONFIG=$PWD/talosconfig KUBECONFIG=$PWD/kubeconfig
talosctl health
kubectl get nodes -o wide
```

Later:

```bash
topf apply --dry-run            # what would change; exit code 2 if anything would
topf apply                      # roll a change out, one node after the other, asks first
topf upgrade --dry-run          # after raising talosVersion or changing the schematic
topf upgrade
# All nodes back to maintenance mode. --full=false wipes only STATE and
# EPHEMERAL, so the installed Talos boots straight into maintenance mode: no
# ISO or PXE needed for the next try. The default (--full) wipes the whole
# install disk, boot partition included.
topf reset --full=false --wait-for-maintenance
```

`--nodes-filter m5-02` limits any command to matching nodes.
