#!/usr/bin/env bash
# Puts Argo CD on pep and hands it the repo: once, and again after pep was
# rebuilt. From then on Argo CD manages everything, itself and its own
# configuration included. See ../../README.md.
#
#   ./install.sh               with ~/.kube/configs/homelab/pep.yaml
#   ./install.sh <kubeconfig>  with another kubeconfig for pep
set -euo pipefail

# Resolved before the cd, so a path relative to where you are works too
kubeconfig=$(realpath "${1:-$HOME/.kube/configs/homelab/pep.yaml}")
cd "$(dirname "$0")"
gitops=../..

k() { kubectl --kubeconfig "$kubeconfig" "$@"; }

# A hub app's chart with pep's values for it, rendered and applied the way
# Argo CD itself does it later (helm template, server-side apply, its field
# manager), so the Application the ApplicationSet hub makes for it takes the
# objects over without a conflict, and no Helm release is left behind. Its
# HTTPRoutes wait for Argo CD: the Gateway API's CRDs come with Envoy Gateway.
apply_hub_app() {
    local chart=$gitops/apps/hub/argocd/$1
    local values=$gitops/clusters/pep/values/argocd/$1.yaml
    helm dependency update "$chart"
    helm template "$1" "$chart" \
        --namespace argocd --include-crds --skip-tests \
        $([[ -f $values ]] && echo --values "$values") \
        --kube-version "$(k version -o json | jq -r .serverVersion.gitVersion)" \
        | yq 'select(.kind != "HTTPRoute")' \
        | k apply --server-side --field-manager argocd-controller -n argocd -f -
}

# Sealed Secrets' sealing key from its backup, before Argo CD starts the
# controller: the controller then keeps it instead of making a new one, so the
# SealedSecrets in Git stay readable. Skipped before the first backup.
if [[ -f backups/sealing-key.sops.yaml ]]; then
    k create namespace sealed-secrets --dry-run=client -o yaml | k apply --server-side -f -
    sops decrypt backups/sealing-key.sops.yaml | k apply --server-side -f -
fi

# talos-operator's state for pep (the Talos PKI and what it last applied),
# from its backup (platforms/talos/talos-operator/03-backup-state.sh), before
# Argo CD starts the operator: it then takes pep over as it is instead of
# making a new PKI. Not a SealedSecret: the operator keeps writing to it, and
# Sealed Secrets would put it back every time.
if [[ -f backups/pep-state.sops.yaml ]]; then
    k create namespace talos-operator --dry-run=client -o yaml | k apply --server-side -f -
    sops decrypt backups/pep-state.sops.yaml | k apply --server-side -f -
fi

# Argo CD itself
k create namespace argocd --dry-run=client -o yaml | k apply --server-side -f -
apply_hub_app argocd
k -n argocd rollout status deployment --timeout 5m
k -n argocd rollout status statefulset --timeout 5m

# Its configuration: the projects, pep as its own cluster (instead of
# "in-cluster"), the ApplicationSets. The ApplicationSet hub then makes
# argocd-pep and argocd-configuration-pep, which keep both on Git.
apply_hub_app argocd-configuration
