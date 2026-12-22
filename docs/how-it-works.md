# How it all fits together

What the parts of the platform are, how they reach each other, and where to look when something is stuck. How a change travels from a merge to production is in the [README](../README.md#how-a-change-gets-deployed). How to create everything is in [Set it up](setup.md).

## The parts

| Layer | Parts | Created by |
|---|---|---|
| AWS | Network, EKS cluster, IAM roles, certificate, image repositories, backup bucket | Your Terraform repo, made from the example in [terraform-aws-platform](https://github.com/atkaridarshan-org/terraform-aws-platform) |
| Argo CD | Argo CD and one root Application | Terraform, the `argocd` stack in the same repo |
| Add-ons | Gateway, DNS, Kargo, Kyverno, Prometheus, Grafana, Loki and the rest | Argo CD, from `clusters/<cluster>/` and `platform/` |
| Services | Bookstore in dev, staging and prod | Argo CD, from `apps/` and the chart in [helm-charts](https://github.com/atkaridarshan-org/helm-charts) |

The root Application reads `clusters/<cluster>/bootstrap/`. That folder holds one Application per add-on and an ApplicationSet, which makes one Application for every `config.yaml` under `apps/`. So everything in the cluster can be traced back to a file in this repo.

## How the parts reach each other

| From | To | For | How it gets access |
|---|---|---|---|
| GitHub Actions | Image registry (ECR) | Push signed images | A short-lived AWS login through GitHub's OIDC provider, one role per image. Only `main` and `v*` tags can push. |
| Kargo | ECR | Find new images | IAM role |
| Kargo | This repo | Commit new versions, open pull requests | GitHub App, Secret `platform-gitops` |
| Kargo | Argo CD | Start a sync and wait until it is healthy | The `kargo.akuity.io/authorized-stage` annotation on each Application |
| Argo CD | This repo | Read what should run | GitHub App, Secret `platform-gitops-repo` |
| Argo CD | `helm-charts` | Read the chart at a release tag | None, the repo is public |
| Kyverno | ECR | Check an image's signature before its pod may start | IAM role |
| Load balancer controller, ExternalDNS, Cluster Autoscaler | AWS | Create the load balancer, DNS records and nodes | One IAM role each |
| Backup jobs | S3 | Store database dumps | IAM role that can only add files |
| Alloy, Prometheus | Pods | Collect logs and metrics | The cluster's own service accounts |

The IAM roles of the load balancer controller, ExternalDNS and Cluster Autoscaler are in the [cluster module](https://github.com/atkaridarshan-org/terraform-aws-platform/tree/main/modules/cluster) of `terraform-aws-platform`, and the others in `terraform/gitops-roles.tf` in this repo. Each one belongs to one service account. Secrets are listed in the [README](../README.md#secrets), and the permissions of each GitHub App in [GitHub Apps](github-apps.md).

## When a change does not arrive

Follow it in the order it travels, and stop at the first step that is wrong:

| Step | Look at | Usual reasons it stops here |
|---|---|---|
| 1. The image is built | The service repo's Actions tab, job `publish` | A failed test or build, or no entry for the image in `images` in `settings.tfvars` of your Terraform repo |
| 2. Kargo sees the version | `kargo.<domain>`, the project's warehouses | Not a `main-*` build or an `X.Y.Z` release |
| 3. Kargo writes it here | `kubectl -n bookstore get stages,promotions` | Automatic promotion is off. For prod, the pull request is waiting for a merge. |
| 4. Argo CD applies it | `argocd.<domain>`, or `kubectl -n argocd get applications` | An error in the values; the Application shows it |
| 5. The pod starts | `kubectl -n <namespace> get pods` and `get events` | Kyverno refused an unsigned image, a missing Secret, or a failing readiness check |
| 6. Users reach it | The service's address, and `kubectl -n <namespace> get httproute` | The namespace is not on the Gateway's list, or the DNS record is still being made |

## Which guide to use

| Situation | Guide |
|---|---|
| An alert fires | [Alert runbooks](alert-runbooks.md) |
| Alerts should reach people by email or Slack | [Get notified about alerts](alert-notifications.md) |
| Data is lost or damaged | [Restore a database](restore-database.md) |
| Create or fix GitHub access for Argo CD, Kargo or the portal | [GitHub Apps](github-apps.md) |
| Add a project | [Add a project](add-a-project.md) |
| Something in Bookstore is broken | The runbook in [bookstore-backend](https://github.com/atkaridarshan-org/bookstore-backend/blob/main/docs/runbook.md) |
| Add a service, upgrade the chart, hold back or roll back a version | [Common tasks](../README.md#common-tasks) |
| Read logs | [Logs](../README.md#logs) |
| Change AWS resources | Your Terraform repo |
| Install the developer portal | [Developer portal](backstage.md) |
