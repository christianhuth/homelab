#!/usr/bin/env bash
# Installs or updates talos-operator from the chart in talos-operator/ (its
# version is pinned in talos-operator/Chart.yaml). See README.md.
#
#   ./install-operator.sh               into the kind cluster talos-bootstrap
#                                       (bootstrap.kubeconfig)
#   ./install-operator.sh <kubeconfig>  into the cluster of that kubeconfig,
#                                       e.g. pep's when the operator moves there
set -euo pipefail

# Resolved before the cd, so a path relative to where you are works too
kubeconfig=$(realpath "${1:-$(dirname "$0")/bootstrap.kubeconfig}")
cd "$(dirname "$0")"

# The upstream chart into talos-operator/charts/. "update", not "build": build
# wants the chart repository added to Helm first. With the exact version in
# Chart.yaml, update fetches just that and leaves Chart.lock as it is.
helm dependency update talos-operator

helm upgrade --install talos-operator talos-operator \
    --kubeconfig "$kubeconfig" \
    --namespace talos-operator --create-namespace \
    --wait
