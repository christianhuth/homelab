#!/usr/bin/env bash
# Makes up a password for Grafana's admin, seals it for a cluster's Sealed
# Secrets controller and writes it into the cluster's values for
# kube-prometheus-stack (grafanaAdminPassword); commit them afterwards. The
# password is never shown and kept nowhere else: read it from the cluster's
# Secret grafana-admin (see ../README.md). Again for a new password, or after
# a new sealing key.
#
#   ./seal-grafana-password.sh                         pep
#   ./seal-grafana-password.sh <cluster> [kubeconfig]  default kubeconfig:
#                                                      ~/.kube/configs/homelab/<cluster>.yaml
set -euo pipefail

cluster=${1:-pep}
kubeconfig=$(realpath "${2:-$HOME/.kube/configs/homelab/$cluster.yaml}")
cd "$(dirname "$0")/.."

# 24 random bytes, 32 characters
password=$(head -c 24 /dev/urandom | base64 | tr '+/' '-_')

# Sealed for exactly this namespace and Secret name: it opens nowhere else
sealed=$(printf '%s' "$password" | kubeseal --kubeconfig "$kubeconfig" --raw \
    --namespace monitoring --name grafana-admin --from-file /dev/stdin)
values=clusters/$cluster/values/monitoring/kube-prometheus-stack.yaml
mkdir -p "$(dirname "$values")"
[[ -f $values ]] || printf -- '---\n{}\n' > "$values"
SEALED=$sealed yq -i '.grafanaAdminPassword = strenv(SEALED)' "$values"
echo "gitops/$values: grafanaAdminPassword sealed"
echo "a new password reaches Grafana on its next start, once Argo CD synced:"
echo "  kubectl --kubeconfig $kubeconfig -n monitoring rollout restart deployment kube-prometheus-stack-grafana"
