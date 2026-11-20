# Kubernetes address ranges

Pod and service CIDRs of the homelab's Kubernetes clusters. They never appear
on the wire, but every node routes them, so they must not overlap the LAN, each
other, or a network we VPN into.

| Cluster | Pods            | Services        |
| ------- | --------------- | --------------- |
| 1       | `10.210.0.0/16` | `10.211.0.0/16` |
| 2       | `10.220.0.0/16` | `10.221.0.0/16` |
| 3       | `10.230.0.0/16` | `10.231.0.0/16` |

Pattern: cluster _N_ gets `10.2N0.0.0/16` for pods and `10.2N1.0.0/16` for
services. `10.2N2` to `10.2N9` stay reserved for that cluster (e.g. a second pod
pool). The pattern ends with cluster 5 (`10.250`/`10.251`).

A pod `/16` with the usual `/24` per node is enough for 256 nodes.

## Why these ranges

- **One range per cluster.** Anything that routes between clusters (Cilium
  ClusterMesh, pod CIDRs announced via BGP, a VPN into the pod network) needs
  pod CIDRs that don't overlap. Picking them now costs nothing. Changing the
  pod CIDR of a running cluster means rebuilding it.
- **Outside the LAN.** The homelab's networks are `192.168.<VLAN-ID>.0/24`
  (see [../ip-plan](../ip-plan/README.md)).
- **Away from every default.** That makes a forgotten setting easy to spot:
  anything outside `10.2x` is a default nobody chose.

  | Default                        | Comes from          | Problem here                                       |
  | ------------------------------ | ------------------- | -------------------------------------------------- |
  | `192.168.0.0/16`               | Calico IP pool      | overlaps the LAN                                   |
  | `10.0.0.0/8`                   | Cilium cluster-pool | same in every cluster, and covers the ranges above |
  | `10.96.0.0/12`                 | kubeadm services    | same in every cluster                              |
  | `10.42.0.0/16`, `10.43.0.0/16` | k3s / RKE2          | same in every cluster                              |
  | `10.244.0.0/16`                | flannel             | same in every cluster                              |

## Where to set them

| Component                         | Pods                                       | Services                         |
| --------------------------------- | ------------------------------------------ | -------------------------------- |
| kubeadm                           | `networking.podSubnet`                     | `networking.serviceSubnet`       |
| k3s / RKE2                        | `cluster-cidr`                             | `service-cidr`                   |
| Talos                             | `cluster.network.podSubnets`               | `cluster.network.serviceSubnets` |
| Cilium (`ipam.mode=cluster-pool`) | `ipam.operator.clusterPoolIPv4PodCIDRList` | --                               |
| Calico (operator)                 | `Installation` `calicoNetwork.ipPools[].cidr` | --                            |

With Cilium in `cluster-pool` mode, Cilium's own setting decides which pod IPs
get handed out. Set the distribution's pod CIDR to the same value anyway, so
nothing else (kube-controller-manager, kube-proxy) works with a different one.

## Not decided here

- Node IPs, API VIPs and LoadBalancer pools. They live on the LAN and come with
  the LAN IP plan.
- IPv6 / dual-stack.
