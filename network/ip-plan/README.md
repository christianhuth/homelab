# IP plan

Every VLAN gets `192.168.<VLAN-ID>.0/24`, with the gateway on `.1`. IPv6 is
off inside the homelab.

The same plan as data, which the playbooks read:
[ansible/inventory/group_vars/all/network.yml](../../ansible/inventory/group_vars/all/network.yml).

## VLANs

| VLAN | Zone        | Network           | Devices                                    |
| ---- | ----------- | ----------------- | ------------------------------------------ |
| 10   | Management  | `192.168.10.0/24` | busquets, xavi, kroos, JK-01..03           |
| 15   | Admin       | `192.168.15.0/24` | sos, WireGuard for admins                  |
| 20   | Services    | `192.168.20.0/24` | nas, PiG (AdGuard)                         |
| 30   | Clients     | `192.168.30.0/24` | phones, tablets, WireGuard for the family  |
| 40   | IoT         | `192.168.40.0/24` | printer, Thermomix                         |
| 50   | Guest       | `192.168.50.0/24` | guest wifi, the dock's port                |
| 60   | Lab infra   | `192.168.60.0/24` | host management of M5-01..03               |
| 61   | Lab storage | `192.168.61.0/24` | Ceph; not routed, no gateway               |
| 62   | Lab VMs     | `192.168.62.0/24` | VMs, Kubernetes nodes, BGP peering         |

Wifi has three SSIDs: home (VLAN 30), IoT (40) and guest (50).

The dock is the main workstation. Three laptops take turns on it, one of them a
work laptop, so its port is in VLAN 50. The dock's network adapter has its own
MAC, so the switch can't tell the laptops apart. Each laptop gets its own
WireGuard peer for admins and reaches management and the lab (SSH, Ansible,
JetKVMs) through it. The fallback when that is broken is the emergency port on
busquets (ether3, VLAN 10).

The mini PCs get VLAN 60 untagged on nic0, so a fresh installation of any
platform reaches the network without VLAN settings. VLAN 62 is tagged on the
same port. nic1 is an access port in VLAN 61.

## Other blocks

| Block              | Use                                                        |
| ------------------ | ---------------------------------------------------------- |
| `192.168.251.0/24` | WireGuard for admins                                       |
| `192.168.252.0/24` | WireGuard for the family                                   |
| `10.20.0.0/16`     | routed lab networks (later)                                |
| `10.30.0.0/16`     | Kubernetes LoadBalancer pools, announced via BGP           |
| see [../kubernetes](../kubernetes/README.md) | pod and service networks, always set explicitly |

Both WireGuard networks end on busquets. The WireGuard that exists today
(Plex from the internet) uses `10.20.20.0/24`. It moves into one of the two
networks before anything uses `10.20.0.0/16`.

## Addresses

Node _N_ gets `.1N` in every network, its JetKVM gets `.2N`.

| Address             | Device    | Today           | Notes                                    |
| ------------------- | --------- | --------------- | ---------------------------------------- |
| 192.168.10.1        | busquets  | 192.168.0.1     | gateway of every VLAN is `.1` on busquets |
| 192.168.10.6        | kroos     | 192.168.0.6     |                                          |
| 192.168.10.8        | xavi      | 192.168.0.8     |                                          |
# IP plan

Every VLAN gets `192.168.<VLAN-ID>.0/24`, with the gateway on `.1`. IPv6 is
off inside the homelab.

The same plan as data, which the playbooks read:
[ansible/inventory/group_vars/all/network.yml](../../ansible/inventory/group_vars/all/network.yml).

## VLANs

| VLAN | Zone        | Network           | Devices                                    |
| ---- | ----------- | ----------------- | ------------------------------------------ |
| 10   | Management  | `192.168.10.0/24` | busquets, xavi, kroos, JK-01..03           |
| 15   | Admin       | `192.168.15.0/24` | sos, WireGuard for admins                  |
| 20   | Services    | `192.168.20.0/24` | nas, PiG (AdGuard)                         |
| 30   | Clients     | `192.168.30.0/24` | phones, tablets, WireGuard for the family  |
| 40   | IoT         | `192.168.40.0/24` | printer, Thermomix                         |
| 50   | Guest       | `192.168.50.0/24` | guest wifi, the dock's port                |
| 60   | Lab infra   | `192.168.60.0/24` | host management of M5-01..03               |
| 61   | Lab storage | `192.168.61.0/24` | Ceph; not routed, no gateway               |
| 62   | Lab VMs     | `192.168.62.0/24` | VMs, Kubernetes nodes, BGP peering         |

Wifi has three SSIDs: home (VLAN 30), IoT (40) and guest (50).

The dock is the main workstation. Three laptops take turns on it, one of them a
work laptop, so its port is in VLAN 50. The dock's network adapter has its own
MAC, so the switch can't tell the laptops apart. Each laptop gets its own
WireGuard peer for admins and reaches management and the lab (SSH, Ansible,
JetKVMs) through it. The fallback when that is broken is the emergency port on
busquets (ether3, VLAN 10).

The mini PCs get VLAN 60 untagged on nic0, so a fresh installation of any
platform reaches the network without VLAN settings. VLAN 62 is tagged on the
same port. nic1 is an access port in VLAN 61.

## Other blocks

| Block              | Use                                                        |
| ------------------ | ---------------------------------------------------------- |
| `192.168.251.0/24` | WireGuard for admins                                       |
| `192.168.252.0/24` | WireGuard for the family                                   |
| `10.20.0.0/16`     | routed lab networks (later)                                |
| `10.30.0.0/16`     | Kubernetes LoadBalancer pools, announced via BGP           |
| see [../kubernetes](../kubernetes/README.md) | pod and service networks, always set explicitly |

Both WireGuard networks end on busquets. The WireGuard that exists today
(Plex from the internet) uses `10.20.20.0/24`. It moves into one of the two
networks before anything uses `10.20.0.0/16`.

## Addresses

Node _N_ gets `.1N` in every network, its JetKVM gets `.2N`.

| Address             | Device    | Today           | Notes                                    |
| ------------------- | --------- | --------------- | ---------------------------------------- |
| 192.168.10.1        | busquets  | 192.168.0.1     | gateway of every VLAN is `.1` on busquets |
| 192.168.10.6        | kroos     | 192.168.0.6     |                                          |
| 192.168.10.8        | xavi      | 192.168.0.8     |                                          |
| 192.168.10.21-23    | JK-01..03 | fixed lease     |                                          |
| 192.168.20.53       | PiG       | 192.168.0.53    | DNS for the whole home                   |
| 192.168.20.55       | nas       | 192.168.0.55    |                                          |
| 192.168.60.11-13    | M5-01..03 | from the start  | nic0, `m5-0N.lab.christianhuth.dev`      |
| 192.168.61.11-13    | M5-01..03 | from the start  | nic1                                     |

## Until the VLANs exist

Everything still runs in the flat `192.168.0.0/24`. Devices that already use
their final address sit in the same flat network. busquets carries the
gateway of their network as an additional address on its LAN bridge:

- `192.168.60.1/24` for the nodes' management addresses
- `192.168.10.1/24` for the JetKVMs. They get their addresses as fixed DHCP
  leases (by MAC) from busquets' DHCP server on the bridge, through a second
  DHCP network for `192.168.10.0/24`
- `192.168.61.0/24` needs nothing, it is not routed

When the VLANs come, the switch ports get their VLANs and busquets moves these
addresses onto VLAN interfaces. Nothing changes on the devices themselves.
                                          |
| 192.168.20.53       | PiG       | 192.168.0.53    | DNS for the whole home                   |
| 192.168.20.55       | nas       | 192.168.0.55    |                                          |
| 192.168.60.11-13    | M5-01..03 | from the start  | nic0, `m5-0N.lab.christianhuth.dev`      |
| 192.168.61.11-13    | M5-01..03 | from the start  | nic1                                     |

## Until the VLANs exist

Everything still runs in the flat `192.168.0.0/24`. Devices that already use
their final address sit in the same flat network. busquets carries the
gateway of their network as an additional address on its LAN bridge:

- `192.168.60.1/24` for the nodes' management addresses
- `192.168.10.1/24` for the JetKVMs. They get their addresses as fixed DHCP
  leases (by MAC) from busquets' DHCP server on the bridge, through a second
  DHCP network for `192.168.10.0/24`
- `192.168.61.0/24` needs nothing, it is not routed

When the VLANs come, the switch ports get their VLANs and busquets moves these
addresses onto VLAN interfaces. Nothing changes on the devices themselves.
