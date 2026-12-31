# Platform GitOps

> **This is a template.** Create your own private repo from it with **Use this template**, then follow [Set it up](docs/setup.md). It installs a complete platform on EKS clusters made with [terraform-aws-platform](https://github.com/atkaridarshan-org/terraform-aws-platform). Status: v0.x, not yet built from start to end in a clean AWS account; [Set it up](docs/setup.md#what-has-been-tested) says what was tested.

What runs in the clusters, and in which version. Argo CD applies whatever is on `main`; nobody deploys with `kubectl` or `helm` by hand.

Owned by `platform-team`; each project's team also owns its own folder under `apps/`.

## The clusters

| Cluster | Runs | Address |
|---|---|---|
| `nonprod` | dev, staging, and Kargo, which moves versions between all environments | `<app>.<non-prod domain>` |
| `prod` | prod, and nothing else | `<app>.<prod domain>` |

Each has its own Argo CD, gateway, monitoring and logs, ideally in its own AWS account. Both run images from one registry, in prod's account, so prod gets exactly the image that staging tested. [ADR 0006](docs/adr/0006-one-argo-cd-per-cluster.md) says why. To save money, [one cluster can run everything](docs/setup.md#one-cluster-instead-of-two).

## What is here

| Path | Holds |
|---|---|
| `clusters/<cluster>/bootstrap/` | What the cluster's root Application syncs: Argo CD projects, one Application per add-on with its version, and the ApplicationSets that find services |
| `clusters/<cluster>/` | What belongs to that cluster only: its gateway and hostnames, project namespaces, and in `values/` its domain, network and AWS roles |
| `platform/<name>/` | Settings of each add-on that every cluster shares, plus the storage class, image policy and Kargo's pipelines |
| `apps/<project>/<environment>/<service>/` | One service in one environment: `config.yaml` pins the chart release, `values.yaml` configures it |
| `apps/bookstore/mongodb/` | Bookstore's database and network rules, the same in every environment |
| `optional/backstage/` | The developer portal, not installed until you [turn it on](docs/backstage.md) |
| `terraform/gitops-roles.tf` | The AWS roles of the backup jobs, to copy into your Terraform repo |
| `scripts/validate.sh` | Checks all of the above; CI runs it on every pull request |

## How it fits together

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/two-clusters-dark.svg">
  <img src="docs/images/two-clusters-light.svg" alt="GitHub Actions builds and signs one image and stores it in Amazon ECR, in prod's account. Kargo in non-prod finds it, commits the version to Git for dev and staging, and opens a pull request for prod that you merge. Each cluster's own Argo CD reads Git and changes only that cluster. Both clusters run the same image." width="100%">
</picture>

Not shown: Terraform creates the AWS side and installs Argo CD, and both clusters read the public chart in [helm-charts](https://github.com/atkaridarshan-org/helm-charts).

[How it all fits together](docs/how-it-works.md) explains the connections and where to look when a change does not arrive.

## How a change gets deployed

```text
pull request -> scripts/validate.sh -> merge to main -> Argo CD syncs
```

Kargo moves images and the Helm chart from one environment to the next. The flow is defined in `platform/delivery/`:

| Environment | Runs | How it gets there |
|---|---|---|
| dev | Newest `main-<commit>` image of each service, newest chart release | Kargo commits the new version to `main` by itself |
| staging | Newest release (`X.Y.Z`) of each service, the chart dev ran | Kargo commits the new version to `main` by itself |
| prod | The images and the chart staging ran | Kargo opens a pull request; merging it is the approval and deploys |

Argo CD polls this repo, so a change can take a few minutes to appear. It also undoes manual changes in the cluster and removes what is deleted here.

Argo CD lists one Application per service and environment. Open one to see the resources it manages.

## How traffic arrives

Each cluster has one load balancer for all projects. The Gateway (`clusters/<cluster>/gateway/`) ends HTTPS with a wildcard certificate and redirects HTTP. A service gets a hostname by setting `route` in its values; ExternalDNS then creates the DNS record. Only namespaces listed on the Gateway may attach routes.

## Which images may run

`platform/policies/` refuses pods in project namespaces whose platform image was not built and signed by the shared pipeline in `ci-workflows`, or has no SBOM signed by it. Images from other registries, such as MongoDB, are not checked. To see the results, run `kubectl get policyreports -A`.

## Monitoring

Prometheus collects metrics from the cluster and Argo CD, and Grafana shows them at `grafana.<domain>` of each cluster. Start with the Platform health and Service overview dashboards; [their README](platform/monitoring/dashboards/README.md) lists them all and says how to add one. Our own alerts are in `platform/monitoring/config/`, and [alert-runbooks.md](docs/alert-runbooks.md) says what to do about each one.

Alerts go nowhere for now: they are only visible in Alertmanager's own UI. Email and Slack are prepared as comments; [alert-notifications.md](docs/alert-notifications.md) says how to turn them on.

## Logs

Grafana Alloy sends the logs of every pod to Loki, which keeps them for 7 days. Read them in Grafana with the Logs explorer dashboard, or write your own query under Explore, data source Loki:

```logql
{namespace="bookstore-prod", container="bookstore-backend"} | level="error"
```

The [logging standard](https://github.com/atkaridarshan-org/.github/blob/main/docs/logging.md) says what services log. Anyone who can sign in to Grafana can read every log, so services must not log passwords or personal data. Loki runs on a single disk without backups. For logs that must be kept, switch `platform/logging/loki-values.yaml` to object storage.

## Backups

Bookstore's prod database is dumped to S3 every night and kept for 30 days. See [restore-database.md](docs/restore-database.md) for running a backup by hand and for getting data back.

## Where to look

| Address | Use it to |
|---|---|
| `argocd.<domain>`, in each cluster | See whether each Application is in sync and healthy, and why not |
| `kargo.<non-prod domain>` | See which image version each environment runs, and what is waiting |
| `grafana.<domain>`, in each cluster | Read metrics and logs |

## Common tasks

**Add a service to a project:** create `apps/<project>/<environment>/<service>/` with a `config.yaml` and a `values.yaml`, copying an existing one. To let Kargo keep its image up to date, also add `platform/delivery/<service>-<environment>.yaml` with a Warehouse and a Stage that uses the task `promote-service`. [These skeletons](https://github.com/atkaridarshan-org/software-templates/tree/main/templates) show the files for each environment.

**Upgrade the chart:** release it in `helm-charts`. Kargo takes it to dev, then staging, and opens a pull request for prod. Images and charts move separately, so neither waits for the other.

**Hold back a chart or an image:** turn off `autoPromotionEnabled` for the stage in `platform/delivery/`, or Kargo moves the environment to the newest version again.

**Add a project:** follow [Add a project](docs/add-a-project.md).

**Roll back:** revert the commit. If Kargo made it, first hold back the version as described above.

## Secrets

Never in this repo. An administrator creates them with `kubectl`, and keeps the values in a password manager, because a new cluster starts without them:

| Cluster | Namespace | Secret | Keys |
|---|---|---|---|
| Both | `argocd` | `platform-gitops-repo`, labelled `argocd.argoproj.io/secret-type: repository` | `type`, `url`, `githubAppID`, `githubAppInstallationID`, `githubAppPrivateKey` |
| Where the environment runs | `bookstore-<environment>` | `bookstore-mongodb` | `root-password`, `app-password` |
| Where the environment runs | `bookstore-<environment>` | `bookstore-backend-db` | `mongoDBURL` |
| Both | `monitoring` | `grafana-admin` | `admin-user`, `admin-password` |
| Non-prod | `kargo` | `kargo-admin` | `ADMIN_ACCOUNT_PASSWORD_HASH` (bcrypt), `ADMIN_ACCOUNT_TOKEN_SIGNING_KEY` |
| Non-prod | `bookstore` | `platform-gitops`, labelled `kargo.akuity.io/cred-type: git` | `repoURL`, `githubAppID`, `githubAppInstallationID`, `githubAppPrivateKey` |

The `platform-gitops-repo` and `platform-gitops` Secrets hold GitHub App credentials. [GitHub Apps](docs/github-apps.md) says how to create the Apps, which permissions they need, and how to store and replace their keys.

`kubectl` talks to one cluster at a time, so check `kubectl config current-context` first. Bookstore, once per environment:

```bash
ns=bookstore-dev
root=$(openssl rand -hex 24) app=$(openssl rand -hex 24)
kubectl -n $ns create secret generic bookstore-mongodb --from-literal=root-password=$root --from-literal=app-password=$app
kubectl -n $ns create secret generic bookstore-backend-db --from-literal=mongoDBURL="mongodb://bookstore:$app@bookstore-mongodb:27017/bookstore"
```

Grafana and Kargo, whose first sign-in is as `admin`. `htpasswd` asks for Kargo's password and passes on only its hash:

```bash
kubectl -n monitoring create secret generic grafana-admin --from-literal=admin-user=admin --from-literal=admin-password="$(openssl rand -hex 24)"
kubectl -n kargo create secret generic kargo-admin \
  --from-literal=ADMIN_ACCOUNT_PASSWORD_HASH="$(htpasswd -nBC 10 "" | tr -d ':\n')" \
  --from-literal=ADMIN_ACCOUNT_TOKEN_SIGNING_KEY="$(openssl rand -base64 32)"
```

To read a generated password: `kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d`.

MongoDB reads its passwords only when its disk is empty. Changing the Secret later does not change them in the database.

This is a starting point. For real use, keep the values in AWS Secrets Manager and let the [External Secrets Operator](https://external-secrets.io) copy them into the cluster. Workloads read ordinary Secrets either way, so nothing else changes. [This decision](https://github.com/atkaridarshan-org/.github/blob/main/docs/adr/0005-secrets.md) describes the target.

## Why it is built this way

| Decision | Record |
|---|---|
| Folders, environments and isolation between projects | [ADR 0001](docs/adr/0001-repository-layout.md) |
| Only signed images in project namespaces | [ADR 0002](docs/adr/0002-only-signed-images-in-project-namespaces.md) |
| Metrics and logs in the cluster | [ADR 0003](docs/adr/0003-metrics-and-logs-in-the-cluster.md) |
| Nightly database dumps | [ADR 0004](docs/adr/0004-nightly-database-dumps.md) |
| Tokens and a script instead of values that Argo CD fills in | [ADR 0005](docs/adr/0005-settings-filled-in-once.md) |
| Separate clusters, each with its own Argo CD, and Kargo only in non-prod | [ADR 0006](docs/adr/0006-one-argo-cd-per-cluster.md) |

How releases move from dev to prod is explained in [this decision](https://github.com/atkaridarshan-org/.github/blob/main/docs/adr/0006-environment-promotion.md).

## License

[MIT](LICENSE)
