#!/usr/bin/env bash
# Creates the throwaway kind cluster talos-bootstrap that runs talos-operator
# for pep's first start, until the operator moves into pep. See README.md.
#
#   ./create-kind-cluster.sh
#
# Its kubeconfig goes to bootstrap.kubeconfig in this folder, not into
# ~/.kube/config, so no kubectl context switches behind your back. Running it
# again leaves an existing cluster as it is. Remove the cluster with:
#   kind delete cluster --name talos-bootstrap --kubeconfig bootstrap.kubeconfig
set -euo pipefail
cd "$(dirname "$0")"

NAME=talos-bootstrap
KUBECONFIG_FILE=bootstrap.kubeconfig

clusters=$(kind get clusters 2>/dev/null)
if grep -qx "$NAME" <<<"$clusters"; then
    echo "kind cluster $NAME exists already"
    # Its kubeconfig again, in case the file is gone
    kind get kubeconfig --name "$NAME" > "$KUBECONFIG_FILE"
else
    kind create cluster --name "$NAME" --kubeconfig "$KUBECONFIG_FILE" --wait 120s
fi

echo "export KUBECONFIG=$PWD/$KUBECONFIG_FILE"
