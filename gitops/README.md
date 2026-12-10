# GitOps

Argo CD on `pep`, the hub, deploys everything above Kubernetes from this
folder, to `pep` and later to the spokes `l8s-01`, `l8s-02`, … (hub and
spoke). Talos itself, below Kubernetes, belongs to talos-operator, which
Argo CD runs on `pep` as a hub app too
([../platforms/talos/talos-operator](../platforms/talos/talos-operator/README.md)).

| Folder | What |
| --- | --- |
| [bootstrap/](bootstrap/) | Per cluster, what has to be in place before Argo CD can manage it, applied by hand. `pep/`: `install.sh` (Argo CD and its configuration), `backups/` with what it restores first (Sealed Secrets' sealing key, talos-operator's state). For any cluster: `backup-sealing-key.sh`, `seal-cloudflare-token.sh`, `seal-grafana-password.sh` |
| [apps/](apps/) | `<group>/<namespace>/<app>/`: one wrapper chart per app, the upstream chart as a dependency plus our values. `baseline/` on every cluster, `hub/` on the hub, later `scenarios/<name>/{hub,spoke}` |
| [apps/hub/argocd/argocd-configuration](apps/hub/argocd/argocd-configuration/) | Argo CD's configuration, a hub app like any other: `files/projects/` (AppProjects), `files/clusters/` (the clusters Argo CD deploys to, with their labels), `files/appsets/` (ApplicationSets) |
| [clusters/](clusters/) | `<cluster>/values/`: a cluster's own values for apps |

## How it fits together

- **`pep`, not `in-cluster`:** [files/clusters/pep.yaml](apps/hub/argocd/argocd-configuration/files/clusters/pep.yaml),
  a cluster Secret for `https://kubernetes.default.svc`, replaces Argo CD's
  built-in entry for its own cluster. Every destination, in projects and
  Applications, names the cluster (`pep`, later `l8s-01`), never a server.
- **Argo CD's configuration** is the hub app `argocd-configuration`: its
  chart passes the manifests in `files/` through unrendered (the
  ApplicationSets' templates use the same `{{ }}` as Helm), projects and
  clusters first (sync waves). `install.sh` applies it once; from then on
  the Application `argocd-configuration-pep` keeps it on Git, as
  `argocd-pep` does with Argo CD itself.
- **The ApplicationSets** make one Application per app and matching cluster:
  - [baseline](apps/hub/argocd/argocd-configuration/files/appsets/baseline.yaml): every app in
    `apps/baseline/`, on every cluster
  - [hub](apps/hub/argocd/argocd-configuration/files/appsets/hub.yaml): every app in `apps/hub/`, on
    clusters with the role `hub`, `argocd` and `argocd-configuration`
    included

  An app in `apps/<group>/<namespace>/<app>/` becomes the Application
  `<app>-<cluster>`, the Helm release `<app>` in the namespace `<namespace>`.
  A new app is a new folder; an app name may appear only once per group.
- **A cluster's own values** go into
  `clusters/<cluster>/values/<namespace>/<app>.yaml`, used when the file
  exists.

| Project | Where | Cluster-wide resources | For |
| --- | --- | --- | --- |
| `hub` | `pep` | all | Argo CD and its configuration, talos-operator, later Cluster API |
| `baseline` | every cluster | all | Sealed Secrets (+ Web), cert-manager, external-dns, Envoy Gateway, MetalLB, monitoring |
| `spoke-platform` | `l8s-*` | all | the spoke side of the scenarios |
| `workloads` | `l8s-*` | `Namespace` only | test apps |
| `default` | nowhere | none | emptied: an Application without a project fails |

## Baseline

What every cluster gets, from [apps/baseline](apps/baseline/):

| App | Namespace | What |
| --- | --- | --- |
| `sealed-secrets` | `sealed-secrets` | Opens the SealedSecrets in Git; one fixed sealing key per cluster |
| `sealed-secrets-web` | `sealed-secrets` | A page to seal a Secret for the cluster, at `https://secrets.<cluster>.lab.christianhuth.dev`; it can't read the cluster's Secrets |
| `cert-manager` | `cert-manager` | Certificates from Let's Encrypt, DNS-01 at Cloudflare: ClusterIssuers `letsencrypt` and `letsencrypt-staging` |
| `external-dns` | `external-dns` | A records at Cloudflare for Services of type LoadBalancer and HTTPRoutes, only in the cluster's subdomain |
| `envoy-gateway` | `envoy-gateway-system` | Envoy Gateway and the Gateway API's CRDs, plus the cluster's shared Gateway |
| `metallb` | `metallb-system` | Addresses for Services of type LoadBalancer (the Gateway's among them), announced by ARP (Layer 2) from one node at a time |
| `kube-prometheus-stack` | `monitoring` | Prometheus, Alertmanager and Grafana, with node-exporter and kube-state-metrics; Grafana's admin password sealed per cluster (the Grafana chart's own would change on every render under Argo CD) |

- **Names:** every cluster has its own subdomain, `<cluster>.lab.christianhuth.dev`;
  its apps are `<app>.<cluster>.lab.christianhuth.dev`. Only that cluster's
  external-dns writes there, marking its records with the cluster's name.
  Ansible's `dns.yml`, which removes A records under `lab` that belong to no
  device, leaves every name below a cluster of its group `clusters` alone.
- **The shared Gateway** (`default` in `envoy-gateway-system`) listens on HTTP
  and HTTPS for `*.<cluster>.lab.christianhuth.dev`, with a wildcard
  certificate from cert-manager. An app only brings an HTTPRoute with its
  hostname (`sectionName: https`); external-dns publishes it, pointing at
  the Gateway's address. HTTP only redirects to HTTPS, through the route
  `default-https-redirect`, which gets no DNS record.
- **The Gateway's address** comes from a Service of type LoadBalancer, which
  MetalLB serves from the cluster's pool (`l2.addresses` in its values; on
  `pep` 192.168.60.100-199, [../network/ip-plan](../network/ip-plan/README.md)).
  MetalLB answers ARP only on the interfaces in `l2.interfaces` (on `pep`
  nic0, `enp2s0`): nic1 sits in the same flat network for now. Layer 2
  until BGP comes (`10.30.0.0/16`).
- **On `pep`:** Argo CD at `https://argocd.pep.lab.christianhuth.dev`,
  Sealed Secrets Web at `https://secrets.pep.lab.christianhuth.dev`,
  talos-operator's UI at `https://talos.pep.lab.christianhuth.dev`. The
  bootstrap leaves HTTPRoutes out (no Gateway API yet); Argo CD adds them.
  The names are public, the Gateway's address isn't: only the home network
  reaches them. That is what the talos-operator's UI, which has no login,
  relies on.
- **Cloudflare's API token** is the one Ansible uses, for the zone
  `christianhuth.dev`, which exists for the lab only
  ([../network/dns](../network/dns/README.md)). `bootstrap/seal-cloudflare-token.sh`
  seals it per cluster into its values for cert-manager and external-dns.
- **A cluster's values** for these apps: `gateway.domain` (Envoy Gateway),
  `external-dns.domainFilters` and `external-dns.txtOwnerId` (external-dns),
  `route.hostname` (Sealed Secrets Web, talos-operator), `cloudflareApiToken`,
  `l2.addresses` and `l2.interfaces` (MetalLB), `grafanaAdminPassword`
  (kube-prometheus-stack).
- **Pod Security:** Talos enforces `baseline` in every namespace. Apps that
  need more bring their namespace with `privileged`: MetalLB (ARP from the
  host's network), kube-prometheus-stack (node-exporter), talos-operator.

## Labels

One subdomain of `k8s.christianhuth.dev` per subject:

| On | Label | Values |
| --- | --- | --- |
| A cluster's entry (`files/clusters/<cluster>.yaml` in argocd-configuration) | `cluster.k8s.christianhuth.dev/role` | `hub`, `spoke` |
| A cluster's entry | `scenario.k8s.christianhuth.dev/<scenario>` | `"true"`, `"false"`, e.g. `scenario.k8s.christianhuth.dev/talos` |
| Generated Applications | `app.k8s.christianhuth.dev/group` | `baseline`, `hub`, later `scenario` |
| Generated Applications of a scenario | `scenario.k8s.christianhuth.dev/name` | e.g. `talos` |

Switching a scenario on or off for a cluster is one line in its entry. The cluster's name needs no label: the
ApplicationSets get it from Argo CD.

## Decisions

- **No resources-finalizer for baseline and hub.** Removing an app's folder
  deletes its Application but leaves what it installed, and so does deleting
  an ApplicationSet (`preserveResourcesOnDeletion`). Argo CD, talos-operator
  or Sealed Secrets (whose CRD takes every SealedSecret and its Secret with
  it) shouldn't vanish through a mistake in Git. The scenarios will get the
  finalizer, so switching one off uninstalls it: delete its Cluster API
  clusters first, then switch it off.
- **Order between Applications:** sync waves only order resources within one
  Application, so `argocd-configuration` orders projects and clusters before
  ApplicationSets, and an app's own custom resources (ClusterIssuers, the Gateway) come after
  its controller. Between the Applications an ApplicationSet makes there is
  no order: one that needs another's CRDs (the Gateway's certificate needs
  cert-manager) fails at first and is tried again (`retry`, up to 10 times
  over about half an hour) until they are there.
- **Argo CD manages itself and its configuration:** `install.sh` renders
  [apps/hub/argocd/argocd](apps/hub/argocd/argocd/) and
  `argocd-configuration` with `helm template` and applies them server-side
  under Argo CD's own field manager, exactly as the Applications
  `argocd-pep` and `argocd-configuration-pep` do afterwards. So they take
  the objects over without a conflict, and no Helm release is left behind.
  A change to either is a change in its folder, not a command.
- **Secrets: Sealed Secrets**, one controller and sealing key per cluster.
  The key never changes (`keyrenewperiod: "0"`), so one backup per cluster
  suffices; `install.sh` puts `pep`'s back before the controller starts.
- **Chart.lock and charts/ stay out of Git**: the dependency versions are
  exact in each `Chart.yaml`; Helm and Argo CD fetch them from there.

## Starting on pep

Once, and again after `pep` was rebuilt, right after `pep`'s first start
from the kind cluster
([../platforms/talos/talos-operator](../platforms/talos/talos-operator/README.md#first-start)),
after its `04-migrate-operator.sh` (the state backup committed and pushed,
the operator in kind stopped). Argo CD reads
the repo without credentials (it is public), so this folder has to be pushed
first. From the repo, in the dev shell:

```bash
gitops/bootstrap/pep/install.sh            # Argo CD, then argocd-configuration
kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml -n argocd get applications --watch
```

Expected: `argocd-pep`, `argocd-configuration-pep`, `talos-operator-pep`
(taking `pep` over with the restored state), `sealed-secrets-pep`,
`sealed-secrets-web-pep`, `cert-manager-pep`, `external-dns-pep`,
`envoy-gateway-pep`, `metallb-pep` and `kube-prometheus-stack-pep`, all
`Synced` and `Healthy` except: external-dns and the issuers wait for the
Cloudflare token, the Gateway's certificate for that too, the Gateway for an
address, and Grafana for its password. Then, once per cluster, and committed
right away:

```bash
gitops/bootstrap/backup-sealing-key.sh     # gitops/bootstrap/pep/backups/sealing-key.sops.yaml
gitops/bootstrap/seal-cloudflare-token.sh  # cloudflareApiToken in gitops/clusters/pep/values/
gitops/bootstrap/seal-grafana-password.sh  # grafanaAdminPassword in gitops/clusters/pep/values/
```

Grafana's admin password, kept only in the cluster:

```bash
kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml -n monitoring get secret grafana-admin \
  -o jsonpath='{.data.admin-password}' | base64 -d | wl-copy   # user admin
```

The web UI at `https://argocd.pep.lab.christianhuth.dev` once the Gateway
has its address, before that through a port-forward; user admin until single
sign-on comes:

```bash
kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d | wl-copy        # admin's password
kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml -n argocd port-forward svc/argocd-server 8080:80
# http://localhost:8080 (server.insecure: TLS ends at the Gateway)
```

## Pull requests

Every pull request that changes `gitops/` gets a comment with what it would
change on the clusters
([../.github/workflows/argocd-diff-preview.yaml](../.github/workflows/argocd-diff-preview.yaml)):
[argocd-diff-preview](https://github.com/dag-andersen/argocd-diff-preview)
starts a throwaway kind cluster with Argo CD (same chart version as on the
hub), lets the ApplicationSets of `main` and of the pull request generate
their Applications, renders them and compares. The ApplicationSets select
their clusters by label, so the cluster entries from
`argocd-configuration/files/clusters/` go into its cluster as they are.

That works as long as they are plain Secrets without credentials, like
`pep`'s. A spoke's entry will hold its credentials and be a SealedSecret,
which the throwaway cluster can't open: it then needs a stand-in without
credentials for the diff.

## Sealing a secret

`kubeseal` finds the controller through `SEALED_SECRETS_CONTROLLER_NAME` and
`_NAMESPACE` from the dev shell; the cluster comes from `--kubeconfig`. A
SealedSecret only opens on the cluster it was sealed for.

```bash
kubectl create secret generic <name> -n <namespace> --from-literal=<key>=<value> --dry-run=client -o yaml \
  | kubeseal --kubeconfig ~/.kube/configs/homelab/pep.yaml -o yaml > <file>.yaml
```

## Next

- Spokes: their bootstrap in `bootstrap/<cluster>/` (e.g. the ServiceAccount
  and ClusterRoleBinding the hub's Argo CD logs in with), and registering
  Cluster API's clusters in Argo CD with their labels.
- Open: the contents of the scenarios.
