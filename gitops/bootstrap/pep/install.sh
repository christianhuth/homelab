#!/usr/bin/env bash
# Puts Argo CD on pep and hands it the repo: once, and again after pep was
# rebuilt or root.yaml changed. From then on Argo CD manages everything,
# itself included. See ../../README.md.
#
#   ./install.sh               with ~/.kube/configs/homelab/pep.yaml
#   ./install.sh <kubeconfig>  with another kubeconfig for pep
set -euo pipefail

# Resolved before the cd, so a path relative to where you are works too
kubeconfig=$(realpath "${1:-$HOME/.kube/configs/homelab/pep.yaml}")
cd "$(dirname "$0")"
gitops=../..

k() { kubectl --kubeconfig "$kubeconfig" "$@"; }

# Sealed Secrets' sealing key from its backup, before Argo CD starts the
# controller: the controller then keeps it instead of making a new one, so the
# SealedSecrets in Git stay readable. Skipped before the first backup.
if [[ -f sealing-key.sops.yaml ]]; then
    k create namespace sealed-secrets --dry-run=client -o yaml | k apply --server-side -f -
    sops decrypt sealing-key.sops.yaml | k apply --server-side -f -
fi

# Argo CD from its chart in apps/hub/argocd/argocd, rendered and applied the
# way Argo CD itself does it later (helm template, server-side apply, its
# field manager), so it takes the objects over without a conflict and no Helm
# release is left behind.
helm dependency update "$gitops/apps/hub/argocd/argocd"
k create namespace argocd --dry-run=client -o yaml | k apply --server-side -f -
helm template argocd "$gitops/apps/hub/argocd/argocd" \
    --namespace argocd --include-crds \
    --kube-version "$(k version -o json | jq -r .serverVersion.gitVersion)" \
    | k apply --server-side --field-manager argocd-controller -n argocd -f -
k -n argocd rollout status deployment --timeout 5m
k -n argocd rollout status statefulset --timeout 5m

k apply --server-side -f root.yaml
