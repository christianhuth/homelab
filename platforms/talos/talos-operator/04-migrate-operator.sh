#!/usr/bin/env bash
# Step 4 of pep's first start: hands pep over from the operator in the kind
# cluster talos-bootstrap to the one Argo CD runs on pep. Stops the operator
# in kind (two operators must never act on pep at once) and puts its state
# from the backup (03-backup-state.sh) on pep, so the operator there takes
# pep over with the same PKI instead of making a new one. See README.md.
#
#   ./04-migrate-operator.sh
#
# Then commit and push the backup; on a pep without Argo CD yet, run
# gitops/bootstrap/pep/install.sh. Then 05-remove-kind-cluster.sh.
set -euo pipefail
cd "$(dirname "$0")"

kind_kubeconfig=$PWD/bootstrap.kubeconfig
pep_kubeconfig=$HOME/.kube/configs/homelab/pep.yaml
backup=../../../gitops/bootstrap/pep/backups/pep-state.sops.yaml

on_kind() { kubectl --kubeconfig "$kind_kubeconfig" -n talos-operator "$@"; }
on_pep() { kubectl --kubeconfig "$pep_kubeconfig" -n talos-operator "$@"; }
# A short fingerprint of the Talos PKI in pep-state, to compare without
# showing it: from a cluster (pki on_kind), or from the backup (pki backup)
pki() {
    if [[ $1 == backup ]]; then
        sops decrypt "$backup" | yq '.data.secretBundle'
    else
        "$@" get secret pep-state -o jsonpath='{.data.secretBundle}'
    fi | tr -d '\n' | sha256sum | cut -c1-16
}

# The backup has to hold the PKI the operator in kind uses
[[ $(pki backup) == $(pki on_kind) ]] \
    || { echo "the backup holds another PKI than kind's: run 03-backup-state.sh first" >&2; exit 1; }

on_kind scale deployment talos-operator --replicas 0
until [[ -z $(on_kind get pods -l app.kubernetes.io/name=talos-operator -o name) ]]; do sleep 2; done
echo "operator in kind stopped"

kubectl --kubeconfig "$pep_kubeconfig" create namespace talos-operator --dry-run=client -o yaml \
    | kubectl --kubeconfig "$pep_kubeconfig" apply --server-side -f -
sops decrypt "$backup" | kubectl --kubeconfig "$pep_kubeconfig" apply --server-side -f -
[[ $(pki on_pep) == $(pki on_kind) ]] \
    || { echo "pep-state on pep holds another PKI than kind's" >&2; exit 1; }
echo "pep-state on pep, same PKI as in kind"

cat <<'EOF'

Next: commit and push gitops/bootstrap/pep/backups/pep-state.sops.yaml. On a
pep without Argo CD yet: gitops/bootstrap/pep/install.sh. Argo CD then starts
the operator on pep (talos-operator-pep). Then 05-remove-kind-cluster.sh.
Until then, the operator in kind comes back with:
  kubectl --kubeconfig bootstrap.kubeconfig -n talos-operator scale deployment talos-operator --replicas 1
EOF
