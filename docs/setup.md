# Set it up

From an empty AWS account to a running platform with Bookstore on it. Terraform creates what lives in AWS and installs Argo CD. Argo CD then installs everything else from your copy of this repo.

## Before you start

- What the [complete Terraform example](https://github.com/atkaridarshan-org/terraform-aws-platform/tree/main/examples/complete) asks for: Terraform, the AWS CLI, kubectl, AWS access, and a public hosted zone in Route 53. Its README also gives the monthly cost.
- A GitHub organization that you own.
- git, perl, openssl and `htpasswd` for the steps here. `scripts/validate.sh` also needs helm, kubeconform and yq.

## 1. Create your repo

1. Choose **Use this template** and create a **private** repo in your organization. It will show your account number and domain, and Kargo commits to it all day.
2. In the organization, create the teams `platform-team` and `bookstore-team`, and give both write access to the repo.
3. In your copy, delete `tests/` and `.github/workflows/release.yml`, which only serve the template.
4. Protect `main` so that changes need a pull request, and let the Kargo App from step 3 bypass that rule, because it commits new versions for dev and staging directly. Rules on private repos need a paid GitHub plan.

## 2. Create the AWS side

Follow the Terraform example, with these differences:

1. In `settings.tfvars`, set `gitops_repo_url` to your new repo, and list the images. Use the lookup command in the file for the exact value of each repo:

   ```hcl
   images = {
     bookstore-backend  = "repo:my-org/bookstore-backend"
     bookstore-frontend = "repo:my-org/bookstore-frontend"
   }
   ```

2. In `argocd/main.tf`, set `gitops_path = "clusters/nonprod/bootstrap"` in the module.
3. Copy `terraform/gitops-roles.tf` from this repo into its `cluster/` folder before applying it. It adds the AWS roles for Kargo, Kyverno and the backups. The `my_service_backup` example in `cluster/main.tf` and `cluster/outputs.tf` can go.
4. **Stop before the `argocd` folder.** Argo CD starts to install as soon as it exists, so this repo has to be filled in first.

## 3. Fill in this repo

```bash
cp settings.example.env settings.env   # then fill it in
scripts/configure.sh
git add -A
scripts/validate.sh
```

Read `git diff --cached`, commit, and get it to `main`. `settings.env` holds no secrets, so keep it in the repo.

Then create the [GitHub Apps](github-apps.md) for Argo CD and Kargo.

## 4. Install Argo CD

Apply the `argocd` folder of the Terraform example. The root Application shows an error until Argo CD may read your private repo: store the App's key as described in [GitHub Apps](github-apps.md#store-the-credentials).

Create the other [Secrets](../README.md#secrets) when their namespaces appear. Pods that need a missing Secret wait for it.

```bash
kubectl -n argocd get applications
```

Some Applications fail at first, because they need another add-on that is not ready yet. Argo CD tries again by itself. Bookstore cannot start yet, because its images do not exist.

If Kargo tried to promote before its Secret existed, that promotion has failed and is not repeated. Promote again at `kargo.<domain>`, or go on: the next new image starts one.

## 5. Deliver Bookstore

1. In the organization, set the Actions variables `AWS_ACCOUNT_ID`, `AWS_REGION` and `PLATFORM_NAME`, with the values from `settings.env`.
2. Fork [bookstore-backend](https://github.com/atkaridarshan-org/bookstore-backend) and [bookstore-frontend](https://github.com/atkaridarshan-org/bookstore-frontend), and turn on Actions in both forks.
3. Merge any change to `main` in both. Kargo deploys the images to dev.
4. Push a version tag in both, for example `v1.0.0`. Kargo deploys it to staging and opens a pull request for prod.

`https://bookstore-dev.<domain>` now answers. If it does not, follow [When a change does not arrive](how-it-works.md#when-a-change-does-not-arrive).

## What you rely on from this organization

Two public repos are used directly, so you do not have to copy them:

| Repo | Used for | If you want your own |
|---|---|---|
| [helm-charts](https://github.com/atkaridarshan-org/helm-charts) | The chart every service is deployed with. Kargo moves each new release to dev and staging by itself | Fork it, and replace its address in `clusters/`, `platform/delivery/` and `scripts/validate.sh` |
| [ci-workflows](https://github.com/atkaridarshan-org/ci-workflows) | Builds and signs images. Kyverno accepts only its signature | Fork it, call the fork from your services, and change `subjectRegExp` in `platform/policies/verify-images.yaml` |

For real use, fork both. Otherwise a change made here can reach your cluster without your review.

## Leave something out

Delete the files, and Argo CD removes the add-on.

| Without | Delete |
|---|---|
| Bookstore | `apps/bookstore/`, `platform/delivery/bookstore.yaml`, the `bookstore-*` files in `clusters/nonprod/namespaces/`, its AppProject in `projects.yaml`, and everything after the first ApplicationSet in `services.yaml` and `services-prod.yaml`. Copy it for your first own [project](add-a-project.md) before you delete it. |
| Kargo | `platform/delivery/`, `kargo-route.yaml` and `values/kargo.yaml` in `clusters/nonprod/`, and the Applications `kargo` and `delivery`. You then change versions in `apps/` by hand. |
| Signature checks | `platform/policies/`, `clusters/nonprod/values/kyverno.yaml`, and the Applications `kyverno` and `policies` |
| Logs | `platform/logging/`, and the Applications `loki` and `alloy` |

The Applications are in `clusters/nonprod/bootstrap/platform.yaml`, and the other files named above without a folder are next to it. Keep the gateway, DNS, cert-manager, the load balancer controller, the autoscaler, storage and monitoring: the rest builds on them.

## What has been tested

| Part | How it was checked |
|---|---|
| Filling in the settings, with and without the portal | CI, on every pull request |
| Plain manifests and Bookstore's chart values | CI, against the Kubernetes schemas. Kinds from add-ons, such as Kargo's, have no schema there and are skipped |
| Argo CD installs a filled-in copy | By hand on local throwaway clusters with sample values. Argo CD created every Application, and everything that needs no AWS became healthy. In two halves, because 8 GB of memory is too little for all of it at once |
| Image policy | On the same clusters: a platform image that cannot be verified is refused, other images start |
| Alerts, dashboards and logs | On the same clusters: the rules and dashboards are loaded, and logs reach Loki |
| `terraform/gitops-roles.tf` | `terraform validate` together with the example. Not applied |
| The settings themselves | They come from a platform that runs on EKS |

Not tested yet: all of it together in a clean AWS account. That includes the load balancer, DNS, node scaling, accepting a signed image, Kargo's promotions and backups with the roles from this repo, and calling `ci-workflows` from another organization. v1.0.0 waits for that.

## Get improvements later

Your repo is a copy and does not follow the template. Watch its [releases](https://github.com/atkaridarshan-org/platform-gitops-template/releases), and carry over what you need in a pull request.
