#!/usr/bin/env bash
# Saves talos-operator's state Secret for pep (the Talos PKI plus the
# operator's last known state) SOPS-encrypted to
# gitops/bootstrap/pep/backups/pep-state.sops.yaml, where pep's bootstrap
# restores it from; commit it afterwards. See README.md.
#
# Once after pep's first start, from the kind cluster; again only after a
# rebuild (a new PKI). The PKI never changes otherwise, and the rest is the
# operator's last known state, which it works out anew from pep.yaml.
#
#   ./backup-state.sh               from the kind cluster talos-bootstrap
#   ./backup-state.sh <kubeconfig>  from another cluster the operator runs in,
#                                   e.g. ~/.kube/configs/homelab/pep.yaml
#
# Encrypting needs only the public age key, not the YubiKey. Every run
# encrypts anew, so the file changes even when the Secret didn't.
set -euo pipefail

# Resolved before the cd, so a path relative to where you are works too
kubeconfig=$(realpath "${1:-$(dirname "$0")/bootstrap/bootstrap.kubeconfig}")
cd "$(dirname "$0")"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Only what a restore needs: no uid, resourceVersion or owner of this cluster
kubectl --kubeconfig "$kubeconfig" -n talos-operator get secret pep-state -o json \
    | jq '{apiVersion, kind, type, metadata: {name: .metadata.name, namespace: .metadata.namespace}, data}' \
    > "$tmp/pep-state.json"
sops encrypt --filename-override pep-state.sops.yaml --input-type json --output-type yaml \
    "$tmp/pep-state.json" > "$tmp/pep-state.sops.yaml"

# Replaced only once the new one is complete
mv "$tmp/pep-state.sops.yaml" ../../../gitops/bootstrap/pep/backups/pep-state.sops.yaml
echo "gitops/bootstrap/pep/backups/pep-state.sops.yaml written"
