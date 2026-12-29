# Add a project

A project is a group of services with one owning team, its own namespaces and its own Kargo pipeline. Bookstore is the example to copy. It is set up once, by `platform-team`.

Replace `shop` with the project's name everywhere. The names must match exactly, because Argo CD and Kargo derive them from each other.

## 1. Team

Create the GitHub team `shop-team` in the organization and add its members. Give it **write** access to this repo: GitHub ignores a code owner without it.

## 2. This repo, in one pull request

| File | Add |
|---|---|
| `clusters/*/bootstrap/projects.yaml` | An AppProject `shop`, limited to the namespaces `shop-dev` and `shop-staging` in non-prod, and `shop-prod` in prod |
| `clusters/<cluster>/namespaces/shop-<environment>.yaml` | One file for each namespace, in the cluster where it runs, with its labels, quota and `default-deny-ingress` policy, copied from `bookstore-<environment>.yaml` |
| The same files | A policy that lets the load balancer reach the services. Copy `web-from-load-balancer` from `apps/bookstore/mongodb/network-policies.yaml` and set its `namespace`. Without it, every request times out. |
| `clusters/*/gateway/gateway.yaml` | The namespaces of that cluster in the list of the `https` listener |
| `platform/delivery/shop.yaml` | A Kargo `Project`, a `ProjectConfig` with the policy `glob:shop-*`, and the `charts` Warehouse, copied from `bookstore.yaml`. Leave out the rest: each service brings its own Warehouse and Stages. |
| `.github/CODEOWNERS` | `/apps/shop/ @__GITHUB_ORG__/shop-team @__GITHUB_ORG__/platform-team` |

Keep the label `project: shop` on the namespaces. It is what makes Kyverno check image signatures and SBOMs there.

## 3. Kargo's Git access

After the merge, Kargo creates the namespace `shop` in non-prod. Put the Kargo App's Secret there, as described in [GitHub Apps](github-apps.md#store-the-credentials), with `project=shop`.

## 4. First service

Add a folder `apps/shop/dev/<service>/`, as described under [Common tasks](../README.md#common-tasks). If the service needs a Secret, create it in `shop-dev` first.

If you use the developer portal, also add a `System` named `shop` to a `catalog-info.yaml` that it reads, with `type: project` and `owner: shop-team`. Its templates then offer the project.

## Check that it works

```bash
kubectl get namespace -l project=shop              # in each cluster
kubectl -n argocd get appproject shop              # in each cluster
kubectl get projects.kargo.akuity.io shop          # in non-prod
```

A project with a database also needs its own manifests and an Application for them in `clusters/<cluster>/bootstrap/`, next to the services. `apps/bookstore/mongodb/` shows how.
