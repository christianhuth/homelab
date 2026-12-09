#!/usr/bin/env bash
# Saves a cluster's Sealed Secrets sealing key, SOPS-encrypted, to
# <cluster>/backups/sealing-key.sops.yaml next to this script; commit it
# afterwards. Without it, a rebuilt cluster gets a new key and no
# SealedSecret in Git can be read anymore. Once per cluster is enough: the
# key never changes (keyrenewperiod "0" in
# apps/baseline/sealed-secrets/sealed-secrets). The cluster's bootstrap puts
# it back (pep: pep/install.sh). See ../README.md.
#
#   ./backup-sealing-key.sh                         pep
#   ./backup-sealing-key.sh <cluster> [kubeconfig]  default kubeconfig:
#                                                   ~/.kube/configs/homelab/<cluster>.yaml
set -euo pipefail

cluster=${1:-pep}
kubeconfig=$(realpath "${2:-$HOME/.kube/configs/homelab/$cluster.yaml}")
cd "$(dirname "$0")"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Every sealing key the controller has, with only what a restore needs
kubectl --kubeconfig "$kubeconfig" -n sealed-secrets get secret \
    -l sealedsecrets.bitnami.com/sealed-secrets-key -o json \
    | jq '{apiVersion: "v1", kind: "List", items: [.items[] | {apiVersion, kind, type,
            metadata: {name: .metadata.name, namespace: .metadata.namespace, labels: .metadata.labels}, data}]}' \
    > "$tmp/keys.json"
[[ $(jq '.items | length' "$tmp/keys.json") -gt 0 ]] || { echo "no sealing key found" >&2; exit 1; }

sops encrypt --filename-override sealing-key.sops.yaml --input-type json --output-type yaml \
    "$tmp/keys.json" > "$tmp/sealing-key.sops.yaml"

# Replaced only once the new one is complete
mkdir -p "$cluster/backups"
mv "$tmp/sealing-key.sops.yaml" "$cluster/backups/sealing-key.sops.yaml"
echo "gitops/bootstrap/$cluster/backups/sealing-key.sops.yaml written"
