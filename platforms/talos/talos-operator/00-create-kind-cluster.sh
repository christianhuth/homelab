#!/usr/bin/env bash
# Step 0 of pep's first start: creates the throwaway kind cluster
# talos-bootstrap that runs talos-operator until the operator moves into pep.
# See README.md.
#
#   ./00-create-kind-cluster.sh
#
# Its kubeconfig goes to bootstrap.kubeconfig in this folder, not into
# ~/.kube/config, so no kubectl context switches behind your back. Running it
# again leaves an existing cluster as it is. 05-remove-kind-cluster.sh
# removes cluster and kubeconfig again.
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
