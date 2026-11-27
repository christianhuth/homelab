# talm

[talm](https://github.com/cozystack/talm) works like Helm: a chart
(`templates/`, `charts/talm/`) rendered with [values.yaml](values.yaml), plus
one file per node in `nodes/`. A node file starts with a `# talm:` modeline
(the node's address and template); what follows is merged over the rendered
template on `talm apply`. talm reads disks and NICs off the live node and fills
the template with them.

Set up with `talm init -p generic -N lab --cluster-endpoint https://192.168.60.10:6443`.
`Chart.yaml` holds defaults for talm's command-line flags; changed there:
`kubernetesVersion` (v1.37.1, like the other two examples). Changed in `values.yaml`: `floatingIP` and `vipLink` (the VIP on nic0),
`clusterName`, `podSubnets`, `serviceSubnets`, `advertisedSubnets` (kubelet and
etcd on 192.168.60.0/24). The node files add the install disk and image, the
hostname, nic0/nic1 by MAC, nic1's storage address, and workloads on control
planes.

The node files hold only these overrides, not a rendered configuration as in
talm's usual workflow (`talm template … -i > nodes/<node>.yaml`, then edited).
So they stay short and a change to one shows up as a small diff. Never run
`talm template -I` on them: it replaces the whole file with the rendered
template and drops the overrides. `talm apply --dry-run` shows the merged
result.

**Install disk:** in maintenance mode, the chart takes the first disk it
finds, often the 2 TB Kioxia. The node files override that with
`diskSelector: model: AirDisk*`, which always wins over `disk`. Check the
`--dry-run` before the first apply.

**Secrets** are not SOPS: `talm init` created them and encrypted them with
`talm.key`, an age key in this folder. The encrypted files are in git;
`talm.key`, `secrets.yaml`, `talosconfig` and `kubeconfig` are not (talm's
own `.gitignore`). Without `talm.key` the secrets can't be decrypted, so it
exists on this laptop only.

## Commands

From this folder, in the dev shell, with the nodes in maintenance mode:

```bash
# Per node: what would go to the node (discovered disks and NICs included)
talm apply -f nodes/m5-01.yaml -i --dry-run
talm apply -f nodes/m5-01.yaml -i       # install and configure; same for m5-02, m5-03

talm bootstrap -f nodes/m5-01.yaml      # etcd, once, on one node
talm kubeconfig -f nodes/m5-01.yaml     # writes ./kubeconfig (not in git)
export KUBECONFIG=$PWD/kubeconfig
talm health -f nodes/m5-01.yaml
kubectl get nodes -o wide
```

Later:

```bash
talm apply -f nodes/m5-01.yaml --dry-run   # drift and what would change
talm apply -f nodes/m5-01.yaml
talm upgrade -f nodes/m5-01.yaml --image factory.talos.dev/metal-installer/806aea9f1e36329539432941306303f3e1ccb881975d1d095797bc082e1051c3:v<version>
talm reset -f nodes/m5-01.yaml --graceful=false --reboot --system-labels-to-wipe STATE --system-labels-to-wipe EPHEMERAL
```
