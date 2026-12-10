#!/usr/bin/env bash
# Step 5 of pep's first start: once Argo CD runs the operator on pep, checks
# that it took pep over (talos-operator-pep Synced and Healthy, pep Ready,
# every node Available, the PKI of the backup), and only then deletes the
# kind cluster talos-bootstrap and its bootstrap.kubeconfig. See README.md.
#
#   ./05-remove-kind-cluster.sh
set -euo pipefail
cd "$(dirname "$0")"

kind_kubeconfig=$PWD/bootstrap.kubeconfig
pep_kubeconfig=$HOME/.kube/configs/homelab/pep.yaml
backup=../../../gitops/bootstrap/pep/backups/pep-state.sops.yaml

on_pep() { kubectl --kubeconfig "$pep_kubeconfig" -n talos-operator "$@"; }
fingerprint() { tr -d '\n' | sha256sum | cut -c1-16; }

app=$(kubectl --kubeconfig "$pep_kubeconfig" -n argocd get application talos-operator-pep \
    -o jsonpath='{.status.sync.status}/{.status.health.status}')
tcp=$(on_pep get taloscontrolplane pep -o jsonpath='{.status.state}')
machines=$(on_pep get talosmachine -o jsonpath='{range .items[*]}{.metadata.name}={.status.state}{"\n"}{end}')
echo "talos-operator-pep: $app, pep: $tcp"
echo "$machines"

[[ $app == Synced/Healthy && $tcp == Ready ]] && ! grep -q -v '=Available$' <<<"$machines" \
    || { echo "not taken over yet; the kind cluster stays" >&2; exit 1; }
[[ $(on_pep get secret pep-state -o jsonpath='{.data.secretBundle}' | fingerprint) \
    == $(sops decrypt "$backup" | yq '.data.secretBundle' | fingerprint) ]] \
    || { echo "the operator on pep uses another PKI than the backup; the kind cluster stays" >&2; exit 1; }

kind delete cluster --name talos-bootstrap --kubeconfig "$kind_kubeconfig"
rm -f "$kind_kubeconfig"
echo "talos-bootstrap and bootstrap.kubeconfig removed"
