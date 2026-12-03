#!/usr/bin/env bash
# Saves talos-operator's state Secret for pep (the Talos PKI plus the
# operator's last known state) SOPS-encrypted to pep-state.sops.yaml; commit
# it afterwards. See README.md.
#
#   ./backup-state.sh               from the kind cluster talos-bootstrap
#   ./backup-state.sh <kubeconfig>  from the cluster the operator runs in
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
mv "$tmp/pep-state.sops.yaml" pep-state.sops.yaml
echo "pep-state.sops.yaml written"
