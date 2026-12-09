#!/usr/bin/env bash
# Hands pep over from the operator in the kind cluster talos-bootstrap to the
# one Argo CD runs on pep, after pep's first start. See README.md.
#
#   ./hand-over.sh prepare  fresh state backup from kind, operator in kind
#                           stopped, the state put on pep; then commit and
#                           push the backup (and, on a pep without Argo CD,
#                           run gitops/bootstrap/pep/install.sh)
#   ./hand-over.sh finish   once Argo CD runs the operator on pep: checks it
#                           took pep over, then deletes the kind cluster
#
# Kubeconfigs: bootstrap.kubeconfig here for kind,
# ~/.kube/configs/homelab/pep.yaml for pep.
set -euo pipefail
cd "$(dirname "$0")"

kind_kubeconfig=$PWD/bootstrap.kubeconfig
pep_kubeconfig=$HOME/.kube/configs/homelab/pep.yaml
backup=../../../../gitops/bootstrap/pep/backups/pep-state.sops.yaml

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

prepare() {
    # 1. The operator's state as it is now, into the repo
    ../backup-state.sh "$kind_kubeconfig"

    # 2. Its operator stopped: two operators must never act on pep at once
    on_kind scale deployment talos-operator --replicas 0
    until [[ -z $(on_kind get pods -l app.kubernetes.io/name=talos-operator -o name) ]]; do sleep 2; done
    echo "operator in kind stopped"

    # 3. The state on pep, before Argo CD starts the operator there: it then
    # takes pep over with this PKI instead of making a new one
    kubectl --kubeconfig "$pep_kubeconfig" create namespace talos-operator --dry-run=client -o yaml \
        | kubectl --kubeconfig "$pep_kubeconfig" apply --server-side -f -
    sops decrypt "$backup" | kubectl --kubeconfig "$pep_kubeconfig" apply --server-side -f -
    [[ $(pki on_kind) == $(pki on_pep) ]] || { echo "pep-state on pep holds another PKI than kind's" >&2; exit 1; }
    echo "pep-state on pep, same PKI as in kind"

    cat <<'EOF'

Next: commit and push gitops/bootstrap/pep/backups/pep-state.sops.yaml.
Argo CD on pep then starts the operator (talos-operator-pep). On a pep
without Argo CD yet: gitops/bootstrap/pep/install.sh. Then ./hand-over.sh finish.
EOF
}

finish() {
    local app health tcp
    app=$(kubectl --kubeconfig "$pep_kubeconfig" -n argocd get application talos-operator-pep \
        -o jsonpath='{.status.sync.status}/{.status.health.status}')
    tcp=$(on_pep get taloscontrolplane pep -o jsonpath='{.status.state}')
    health=$(on_pep get talosmachine -o jsonpath='{range .items[*]}{.metadata.name}={.status.state}{"\n"}{end}')
    echo "talos-operator-pep: $app, pep: $tcp"
    echo "$health"
    [[ $app == Synced/Healthy && $tcp == Ready ]] \
        && ! grep -q -v '=Available$' <<<"$health" \
        || { echo "not taken over yet; the kind cluster stays" >&2; exit 1; }
    [[ $(pki on_pep) == $(pki backup) ]] \
        || { echo "the operator on pep uses another PKI than the backup" >&2; exit 1; }

    kind delete cluster --name talos-bootstrap --kubeconfig "$kind_kubeconfig"
}

case ${1:-} in
    prepare) prepare ;;
    finish) finish ;;
    *) awk 'NR > 1 && !/^#/ {exit} NR > 1 {sub(/^# ?/, ""); print}' "$0"; exit 1 ;;
esac
