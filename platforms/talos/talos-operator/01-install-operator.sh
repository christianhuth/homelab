#!/usr/bin/env bash
# Step 1 of pep's first start: puts talos-operator and pep's
# TalosControlPlane into the kind cluster talos-bootstrap, from the chart
# Argo CD runs them with on pep (gitops/apps/hub/talos-operator/talos-operator)
# and pep's values for it, rendered and applied the way Argo CD does it (helm
# template, server-side apply): the same objects at any time, and no Helm
# release. See README.md.
#
#   ./01-install-operator.sh               into talos-bootstrap (bootstrap.kubeconfig)
#   ./01-install-operator.sh <kubeconfig>  into the cluster of that kubeconfig
set -euo pipefail

# Resolved before the cd, so a path relative to where you are works too
kubeconfig=$(realpath "${1:-$(dirname "$0")/bootstrap.kubeconfig}")
cd "$(dirname "$0")"
chart=../../../gitops/apps/hub/talos-operator/talos-operator
values=../../../gitops/clusters/pep/values/talos-operator/talos-operator.yaml

k() { kubectl --kubeconfig "$kubeconfig" "$@"; }
apply() { k apply --server-side --field-manager argocd-controller -n talos-operator -f -; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The upstream chart into the chart's charts/, at the exact version in its
# Chart.yaml. "update", not "build": build wants the chart repository added
# to Helm first. Neither charts/ nor the Chart.lock it writes are in Git.
helm dependency update "$chart"
helm template talos-operator "$chart" \
    --namespace talos-operator --include-crds --skip-tests \
    $([[ -f $values ]] && echo --values "$values") \
    --kube-version "$(k version -o json | jq -r .serverVersion.gitVersion)" \
    > "$tmp/manifests.yaml"

# The CRDs first: pep's TalosControlPlane only applies once they are there
yq 'select(.kind == "CustomResourceDefinition")' "$tmp/manifests.yaml" | apply
k wait --for condition=established --timeout 60s \
    $(yq -N 'select(.kind == "CustomResourceDefinition") | "crd/" + .metadata.name' "$tmp/manifests.yaml")

k create namespace talos-operator --dry-run=client -o yaml | apply
# Not the web UI's HTTPRoute: kind has no Gateway API
yq 'select(.kind != "CustomResourceDefinition" and .kind != "HTTPRoute")' "$tmp/manifests.yaml" | apply
k -n talos-operator rollout status deployment --timeout 5m
