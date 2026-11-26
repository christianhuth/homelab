# nic0 and nic1 by MAC, as on Proxmox: nic0 is on xavi's odd ports, nic1 on
# the even ones. nic0 takes its address from busquets (a fixed lease, the
# address PXE and maintenance mode use too); nic1 gets the storage address.
apiVersion: v1alpha1
kind: LinkAliasConfig
name: nic0
selector:
  match: mac(link.permanent_addr) == "{{ .Node.Data.nic0_mac }}"
---
apiVersion: v1alpha1
kind: LinkAliasConfig
name: nic1
selector:
  match: mac(link.permanent_addr) == "{{ .Node.Data.nic1_mac }}"
---
apiVersion: v1alpha1
kind: DHCPv4Config
name: nic0
---
apiVersion: v1alpha1
kind: LinkConfig
name: nic1
up: true
addresses:
  - address: {{ .Node.Data.storage_ip }}/24
