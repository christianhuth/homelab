# GitOps

Argo CD on `pep`, the hub, deploys everything above Kubernetes from this
folder, to `pep` and later to the spokes `l8s-01`, `l8s-02`, … (hub and
spoke). Talos itself, below Kubernetes, stays with talos-operator
([../platforms/talos](../platforms/talos/README.md)).

| Folder | What |
| --- | --- |
| [bootstrap/](bootstrap/) | Per cluster, what has to be in place before Argo CD can manage it, applied by hand. `pep/`: `install.sh` (Argo CD and `argocd-bootstrap`), `root.yaml`, the sealing key backup. `backup-sealing-key.sh` for any cluster |
| [projects/](projects/) | AppProjects, split by blast radius |
| [clusters/](clusters/) | `<cluster>.yaml`: the cluster's entry in Argo CD, with its labels. `<cluster>/values/`: its own values for apps |
| [appsets/](appsets/) | ApplicationSets: which apps go to which clusters, by label |
| [apps/](apps/) | `<group>/<namespace>/<app>/`: one wrapper chart per app, the upstream chart as a dependency plus our values. `baseline/` on every cluster, `hub/` on the hub, later `scenarios/<name>/{hub,spoke}` |

## How it fits together

- **`argocd-bootstrap`** (in [bootstrap/pep/root.yaml](bootstrap/pep/root.yaml))
  syncs the top level of `projects/`, `clusters/` and `appsets/` from Git,
  projects and clusters first (sync waves). Subfolders, like
  `clusters/<cluster>/values`, are left out. It is applied by `install.sh`,
  not from Git: after a change to `root.yaml`, run `install.sh` again.
- **The ApplicationSets** make one Application per app and matching cluster:
  - [baseline](appsets/baseline.yaml): every app in `apps/baseline/`, on
    every cluster
  - [hub](appsets/hub.yaml): every app in `apps/hub/`, on clusters with the
    role `hub`

  An app in `apps/<group>/<namespace>/<app>/` becomes the Application
  `<app>-<cluster>`, the Helm release `<app>` in the namespace `<namespace>`.
  A new app is a new folder; an app name may appear only once per group.
- **A cluster's own values** go into
  `clusters/<cluster>/values/<namespace>/<app>.yaml`, used when the file
  exists.

| Project | Where | Cluster-wide resources | For |
| --- | --- | --- | --- |
| `argocd-bootstrap` | `pep`, namespace `argocd` | none | the Application `argocd-bootstrap` only |
| `hub` | `pep` | all | Argo CD, talos-operator, later Cluster API |
| `baseline` | every cluster | all | Sealed Secrets, later cert-manager, monitoring, ingress |
| `spoke-platform` | `l8s-*` | all | the spoke side of the scenarios |
| `workloads` | `l8s-*` | `Namespace` only | test apps |
| `default` | nowhere | none | emptied: an Application without a project fails |

## Labels

One subdomain of `k8s.christianhuth.dev` per subject:

| On | Label | Values |
| --- | --- | --- |
| A cluster's entry (`clusters/<cluster>.yaml`) | `cluster.k8s.christianhuth.dev/role` | `hub`, `spoke` |
| A cluster's entry | `scenario.k8s.christianhuth.dev/<scenario>` | `"true"`, `"false"`, e.g. `scenario.k8s.christianhuth.dev/talos` |
| Generated Applications | `app.k8s.christianhuth.dev/group` | `baseline`, `hub`, later `scenario` |
| Generated Applications of a scenario | `scenario.k8s.christianhuth.dev/name` | e.g. `talos` |

Switching a scenario on or off for a cluster is one line in its
`clusters/<cluster>.yaml`. The cluster's name needs no label: the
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
  Application, so `argocd-bootstrap` orders projects before ApplicationSets.
  Between the Applications an ApplicationSet makes there is no order; one
  that needs another's CRDs syncs again until they are there.
- **Argo CD manages itself:** `install.sh` renders its chart in
  [apps/hub/argocd/argocd](apps/hub/argocd/argocd/) with `helm template` and
  applies it server-side under Argo CD's own field manager, exactly as the
  Application `argocd-pep` does afterwards. So Argo CD takes the objects over
  without a conflict, and no Helm release is left behind. A change to Argo
  CD is a change in that folder, not a command.
- **Secrets: Sealed Secrets**, one controller and sealing key per cluster.
  The key never changes (`keyrenewperiod: "0"`), so one backup per cluster
  suffices; `install.sh` puts `pep`'s back before the controller starts.
- **Chart.lock and charts/ stay out of Git**: the dependency versions are
  exact in each `Chart.yaml`; Helm and Argo CD fetch them from there.

## Starting on pep

Once, and again after `pep` was rebuilt or `root.yaml` changed. Argo CD reads
the repo without credentials (it is public), so this folder has to be pushed
first. From the repo, in the dev shell:

```bash
gitops/bootstrap/pep/install.sh            # Argo CD on pep, then argocd-bootstrap
kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml -n argocd get applications --watch
```

Expected: `argocd-bootstrap`, then `argocd-pep` and `sealed-secrets-pep`, all
`Synced` and `Healthy`. Then, once per cluster, and committed right away:

```bash
gitops/bootstrap/backup-sealing-key.sh   # gitops/bootstrap/pep/sealing-key.sops.yaml
```

The web UI, until it gets an ingress and single sign-on:

```bash
kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d | wl-copy        # admin's password
kubectl --kubeconfig ~/.kube/configs/homelab/pep.yaml -n argocd port-forward svc/argocd-server 8080:443
# https://localhost:8080, user admin
```

## Sealing a secret

`kubeseal` finds the controller through `SEALED_SECRETS_CONTROLLER_NAME` and
`_NAMESPACE` from the dev shell; the cluster comes from `--kubeconfig`. A
SealedSecret only opens on the cluster it was sealed for.

```bash
kubectl create secret generic <name> -n <namespace> --from-literal=<key>=<value> --dry-run=client -o yaml \
  | kubeseal --kubeconfig ~/.kube/configs/homelab/pep.yaml -o yaml > <file>.yaml
```

## Next

- talos-operator into `pep` as a hub app: seal `pep-state`, stop the
  operator in the kind cluster, then the app with the SealedSecret ahead of
  `pep.yaml`. The operator must find the state before it sees `pep`, or it
  creates a new PKI.
- Spokes: their bootstrap in `bootstrap/<cluster>/` (e.g. the ServiceAccount
  and ClusterRoleBinding the hub's Argo CD logs in with), and registering
  Cluster API's clusters in Argo CD with their labels.
- Open: the structure of `clusters/`; the contents of the scenarios.
