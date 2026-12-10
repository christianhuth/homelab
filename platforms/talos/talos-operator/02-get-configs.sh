#!/usr/bin/env bash
# Writes pep's kubeconfig to ~/.kube/configs/homelab/pep.yaml and its
# talosconfig to ~/.talos/configs/homelab/pep.yaml, both from the Secrets
# talos-operator keeps. Overwrites them, e.g. after a rebuild. See README.md.
#
# Step 2 of pep's first start, once pep is Ready, from the kind cluster.
# Both certificates are valid for a year; new ones come from the PKI's backup
# (README.md, Renewing access), not from here.
#
#   ./02-get-configs.sh               from the kind cluster talos-bootstrap
#   ./02-get-configs.sh <kubeconfig>  from another cluster the operator runs in,
#                                     e.g. ~/.kube/configs/homelab/pep.yaml
set -euo pipefail

kubeconfig=$(realpath "${1:-$(dirname "$0")/bootstrap.kubeconfig}")

KUBE_CONFIG=~/.kube/configs/homelab/pep.yaml
TALOS_CONFIG=~/.talos/configs/homelab/pep.yaml

# Both hold keys: only readable by you
umask 077
mkdir -p "$(dirname "$KUBE_CONFIG")" "$(dirname "$TALOS_CONFIG")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

k() { kubectl --kubeconfig "$kubeconfig" -n talos-operator "$@"; }

k get secret pep-kubeconfig -o jsonpath='{.data.kubeconfig}' | base64 -d > "$tmp/kubeconfig"
k get secret pep-talosconfig -o jsonpath='{.data.pep\.talosconfig}' | base64 -d > "$tmp/talosconfig"

# The context as just "pep", not Talos' "admin@pep"
kubectl --kubeconfig "$tmp/kubeconfig" config rename-context admin@pep pep > /dev/null

# The operator's talosconfig names no endpoints: talosctl goes to the nodes'
# own addresses (not the VIP, which depends on etcd), as listed in pep.yaml
mapfile -t nodes < <(k get taloscontrolplane pep -o jsonpath='{range .spec.metalSpec.machines[*]}{.address}{"\n"}{end}')
talosctl --talosconfig "$tmp/talosconfig" config endpoint "${nodes[@]}"

mv "$tmp/kubeconfig" "$KUBE_CONFIG"
mv "$tmp/talosconfig" "$TALOS_CONFIG"

echo "kubeconfig:  $KUBE_CONFIG"
echo "talosconfig: $TALOS_CONFIG (endpoints ${nodes[*]})"
echo "  export TALOSCONFIG=$TALOS_CONFIG"
