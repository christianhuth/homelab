#!/usr/bin/env bash
# Seals Cloudflare's API token (cloudflare_api_token in the Ansible secrets)
# for a cluster's Sealed Secrets controller and writes it into the cluster's
# values for cert-manager and external-dns (cloudflareApiToken); commit them
# afterwards. The token itself is never shown. Again after a new token, or a
# new sealing key. See ../README.md.
#
#   ./seal-cloudflare-token.sh                         pep
#   ./seal-cloudflare-token.sh <cluster> [kubeconfig]  default kubeconfig:
#                                                      ~/.kube/configs/homelab/<cluster>.yaml
set -euo pipefail

cluster=${1:-pep}
kubeconfig=$(realpath "${2:-$HOME/.kube/configs/homelab/$cluster.yaml}")
cd "$(dirname "$0")/.."

token=$(sops decrypt --extract '["cloudflare_api_token"]' ../ansible/inventory/group_vars/all/secrets.sops.yaml)

# namespace/app of each app that uses it, as in apps/baseline
for app in cert-manager/cert-manager external-dns/external-dns; do
    namespace=${app%%/*}
    # Sealed for exactly this namespace and Secret name: it opens nowhere else
    sealed=$(printf '%s' "$token" | kubeseal --kubeconfig "$kubeconfig" --raw \
        --namespace "$namespace" --name cloudflare-api-token --from-file /dev/stdin)
    values=clusters/$cluster/values/$app.yaml
    mkdir -p "$(dirname "$values")"
    [[ -f $values ]] || printf -- '---\n{}\n' > "$values"
    SEALED=$sealed yq -i '.cloudflareApiToken = strenv(SEALED)' "$values"
    echo "gitops/$values: cloudflareApiToken sealed"
done
