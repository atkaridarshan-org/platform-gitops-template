# Set it up

From empty AWS accounts to a running platform with Bookstore on it. Terraform creates what lives in AWS and installs Argo CD. Argo CD then installs everything else from your copy of this repo.

You build two clusters: `nonprod` for dev, staging and Kargo, and `prod`. If that costs too much, read [One cluster instead of two](#one-cluster-instead-of-two) first.

## Before you start

- What the [complete Terraform example](https://github.com/atkaridarshan-org/terraform-aws-platform/tree/v0.3.1/examples/complete) asks for: Terraform, the AWS CLI, kubectl, AWS access, and a public hosted zone in Route 53. Its README also gives the monthly cost, which you pay for each cluster.
- Two AWS accounts, one for prod and one for non-prod. A mistake or a leaked key in one then cannot reach the other. Both clusters in one account works too, as long as their names differ.
- A domain for each cluster, neither inside the other, such as `nonprod.example.com` and `prod.example.com`. Each account needs a hosted zone that covers its own.
- A GitHub organization that you own.
- git, perl, openssl and `htpasswd` for the steps here. `scripts/validate.sh` also needs helm, kubeconform and yq.

## 1. Create your repo

1. Choose **Use this template** and create a **private** repo in your organization. It will show your account numbers and domains, and Kargo commits to it all day.
2. In the organization, create the teams `platform-team` and `bookstore-team`, and give both write access to the repo.
3. In your copy, delete `tests/` and `.github/workflows/release.yml`, which only serve the template.
4. Protect `main` so that changes need a pull request, and let the Kargo App from step 3 bypass that rule, because it commits new versions for dev and staging directly. Rules on private repos need a paid GitHub plan.

## 2. Create the AWS side

In your Terraform repo, copy the example folder twice, once as `nonprod` and once as `prod`. Each gets its own `settings.tfvars` and state bucket:

| Setting | `nonprod` | `prod` |
|---|---|---|
| `account_id`, `name`, `domain` | Of non-prod | Of prod |
| `gitops_repo_url` | Your new repo | The same |
| `gitops_path` | `clusters/nonprod/bootstrap` | `clusters/prod/bootstrap` |
| `images` | Not used | Every image, see below |
| `pull_account_ids` | Not used | Non-prod's account number, or leave it out if both share an account |
| `registry_arn` | Prod's registry, as `arn:aws:ecr:<region>:<prod account>:repository/<prod name>` | Leave it out |

Use the lookup command in the file for the exact value of each repo in `images`:

```hcl
images = {
  bookstore-backend  = "repo:my-org/bookstore-backend"
  bookstore-frontend = "repo:my-org/bookstore-frontend"
}
```

Then change three things in the copies:

- Delete `registry/` and `backups/` from `nonprod`. Prod has the only registry, and only prod is backed up.
- Copy `terraform/gitops-roles.tf` from this repo into prod's `cluster/` folder. It adds the AWS roles of the backup jobs. The `my_service_backup` example in `cluster/main.tf` and `cluster/outputs.tf` can go, in both.
- In prod, remove `kargo` from `registry_reader_role` in `cluster/main.tf` and from `role_arns` in `cluster/outputs.tf`, because Kargo runs only in non-prod.

Apply prod's `registry/` first, because non-prod needs it. Then follow the example in both folders, but **stop before the `argocd` folder.** Argo CD starts to install as soon as it exists, so this repo has to be filled in first.

You can build prod's cluster later, and pay for one until then. For `PROD_VPC_ID` and `PROD_CERTIFICATE_ARN` in the next step, enter made-up values of the right form, and replace them in `clusters/prod/` once you have the real ones. Nothing reads that folder before prod has an Argo CD.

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

Do this for `nonprod` first. Continue with step 5 until Bookstore runs in dev and staging, and only then repeat this step for `prod`.

Apply the `argocd` folder. The root Application shows an error until Argo CD may read your private repo: store the App's key as described in [GitHub Apps](github-apps.md#store-the-credentials).

Create the other [Secrets](../README.md#secrets) of this cluster when their namespaces appear. Pods that need a missing Secret wait for it.

```bash
kubectl -n argocd get applications
```

Some Applications fail at first, because they need another add-on that is not ready yet. Argo CD tries again by itself. Bookstore cannot start yet, because its images do not exist.

If Kargo tried to promote before its Secret existed, that promotion has failed and is not repeated. Promote again at `kargo.<non-prod domain>`, or go on: the next new image starts one.

## 5. Deliver Bookstore

1. In the organization, set the Actions variables `AWS_ACCOUNT_ID`, `AWS_REGION` and `PLATFORM_NAME`, with the values of `PROD_AWS_ACCOUNT_ID`, `PROD_AWS_REGION` and `PROD_PLATFORM_NAME` in `settings.env`. They tell the pipeline where the registry is.
2. Fork [bookstore-backend](https://github.com/atkaridarshan-org/bookstore-backend) and [bookstore-frontend](https://github.com/atkaridarshan-org/bookstore-frontend), and turn on Actions in both forks.
3. Merge any change to `main` in both. Kargo deploys the images to dev.
4. Push a version tag in both, for example `v1.0.0`. Kargo deploys it to staging and opens a pull request for prod.

`https://bookstore-dev.<non-prod domain>` now answers. After you merge the pull request, and once prod has its Argo CD, so does `https://bookstore.<prod domain>`. If one does not, follow [When a change does not arrive](how-it-works.md#when-a-change-does-not-arrive).

## One cluster instead of two

One cluster costs about half and is fine for trying the platform out. The price is that nothing separates prod from the rest: a broken add-on upgrade, a full node or a mistake in dev can take prod down with it.

Follow the steps above with these differences:

- Use one AWS account, one domain and one copy of the Terraform example, with everything in it: `registry/`, `backups/`, `gitops-roles.tf` and the role for Kargo. Leave out `pull_account_ids` and `registry_arn`, and set `gitops_path` to `clusters/nonprod/bootstrap`.
- In `settings.env`, set `SEPARATE_PROD=false` and fill in only the `NONPROD_` values. `scripts/configure.sh` then moves prod's files into `clusters/nonprod/` and removes `clusters/prod/`.
- For the Actions variables in step 5, use the `NONPROD_` values.
- Where these guides say `clusters/prod/` or "the prod cluster", read `clusters/nonprod/` and your only cluster.

Splitting it later is a migration, not a setting, so choose two clusters from the start if prod will hold real data. **Do not simply move prod's files to `clusters/prod/`:** Argo CD deletes what disappears from its folder, and with the namespace `bookstore-prod` it deletes the database and its disk. Build the new cluster next to the old one, [back up and restore](restore-database.md) the data, check it, and only then remove prod from the old cluster.

## What you rely on from this organization

Two public repos are used directly, so you do not have to copy them:

| Repo | Used for | If you want your own |
|---|---|---|
| [helm-charts](https://github.com/atkaridarshan-org/helm-charts) | The chart every service is deployed with. Kargo moves each new release to dev and staging by itself | Fork it, and replace its address in `clusters/`, `platform/delivery/` and `scripts/validate.sh` |
| [ci-workflows](https://github.com/atkaridarshan-org/ci-workflows) | Builds and signs images, and attaches a signed SBOM. Kyverno requires both | Fork it, call the fork from your services, and change `subjectRegExp` in `platform/policies/verify-images.yaml` |

For real use, fork both. Otherwise a change made here can reach your cluster without your review.

## Leave something out

Delete the files, and Argo CD removes the add-on.

| Without | Delete |
|---|---|
| Bookstore | `apps/bookstore/`, `platform/delivery/bookstore.yaml`, the `bookstore-*` files in `clusters/*/namespaces/`, its AppProject in each `projects.yaml`, and everything after the first ApplicationSet in `services.yaml` and `services-prod.yaml`. Copy it for your first own [project](add-a-project.md) before you delete it. |
| Kargo | `platform/delivery/`, `kargo-route.yaml` and `values/kargo.yaml` in `clusters/nonprod/`, and the Applications `kargo` and `delivery` there. You then change versions in `apps/` by hand. |
| Signature checks | `platform/policies/`, `clusters/*/values/kyverno.yaml`, and the Applications `kyverno` and `policies` in both clusters |
| Logs | `platform/logging/`, and the Applications `loki` and `alloy` in both clusters |

The Applications are in `clusters/<cluster>/bootstrap/platform.yaml`, and the other files named above without a folder are next to it. Keep the gateway, DNS, cert-manager, the load balancer controller, the autoscaler, storage and monitoring: the rest builds on them.

## What has been tested

| Part | How it was checked |
|---|---|
| Filling in the settings, for one cluster and for two, with and without the portal | CI, on every pull request |
| Plain manifests and Bookstore's chart values | CI, against the Kubernetes schemas. Kinds from add-ons, such as Kargo's, have no schema there and are skipped |
| Argo CD installs a filled-in copy | By hand on local throwaway clusters with sample values. Argo CD created every Application, and everything that needs no AWS became healthy. In two halves, because 8 GB of memory is too little for all of it at once |
| Image policy | On the same clusters: a platform image that cannot be verified is refused, other images start |
| Alerts, dashboards and logs | On the same clusters: the rules and dashboards are loaded, and logs reach Loki |
| Separate prod | On local clusters, one for each folder in `clusters/`, without monitoring and logs: each creates only its own Applications and namespaces. Kargo skips the Argo CD step for prod, and only for prod |
| Developer portal with two clusters | On two local clusters: one portal in prod read the Applications and pods of dev, staging and prod |
| `terraform/gitops-roles.tf` | `terraform validate` together with the example. Not applied |
| The settings themselves | They come from a platform that runs on EKS |

Not tested yet: all of it together in clean AWS accounts. That includes the load balancer, DNS, node scaling, accepting a signed image, Kargo's promotions, backups with the roles from this repo, non-prod pulling images and checking signatures from prod's account, and calling `ci-workflows` from another organization. v1.0.0 waits for that.

## Get improvements later

Your repo is a copy and does not follow the template. Watch its [releases](https://github.com/atkaridarshan-org/platform-gitops-template/releases), and carry over what you need in a pull request.
