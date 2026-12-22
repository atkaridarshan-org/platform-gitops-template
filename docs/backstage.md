# Developer portal

[Backstage](https://backstage.io) gives every service a page with its owner, docs, builds and deployments, and creates new services from templates. It is optional and takes the most work to set up, because the app has the organization's name built in. Install it once the rest of the platform works.

It runs in the prod cluster, because people depend on it, and it reads what happens in that cluster only. So for now a service's page shows its deployments in prod but not in dev and staging. The links to Grafana and Kargo lead to non-prod. A template that adds a service to prod fills in the non-prod domain, so correct the hostname in its pull request.

## 1. Your own copy of the app

1. Fork [backstage](https://github.com/atkaridarshan-org/backstage) and [software-templates](https://github.com/atkaridarshan-org/software-templates). In both, replace `atkaridarshan-org` with your organization where it names your own repos: `git grep atkaridarshan-org` lists the places. The templates also expect a deployment repo named `platform-gitops`.
2. Add `backstage` to `images` in prod's `settings.tfvars` in your Terraform repo, and apply the `registry` stack.
3. Merge a change to `main` in the fork, so that an image exists.

## 2. Access

1. Create the portal's [GitHub App](github-apps.md).
2. Give the portal a read-only Argo CD account. In prod's `argocd` stack in your Terraform repo, add this to the module and apply it:

   ```hcl
   extra_values = [yamlencode({
     configs = {
       cm   = { "accounts.backstage" = "apiKey" }
       rbac = { "policy.csv" = "p, backstage, applications, get, */*, allow" }
     }
   })]
   ```

## 3. Turn it on

```bash
cp -R optional/backstage/. .
git rm -rq optional
git add -A
scripts/validate.sh
```

In `apps/platform/prod/backstage/values.yaml`, set `image.tag` to the image you built, `main-<commit>`. Open a pull request and merge it.

The namespace `platform-prod` appears in the prod cluster after the merge. Create the Secret there. The token comes from prod's Argo CD:

```bash
argocd login argocd.<prod domain> --username admin
kubectl -n platform-prod create secret generic backstage \
  --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 24)" \
  --from-literal=GITHUB_APP_ID=<app id> \
  --from-literal=GITHUB_APP_CLIENT_ID=<client id> \
  --from-literal=GITHUB_APP_CLIENT_SECRET=<client secret> \
  --from-file=GITHUB_APP_PRIVATE_KEY=<path to the .pem file> \
  --from-literal=ARGOCD_AUTH_TOKEN="$(argocd account generate-token --account backstage)"
```

Also give Kargo its Git access in the namespace `platform` in non-prod, as described in [GitHub Apps](github-apps.md#store-the-credentials).

## How it is updated

The portal has only prod. Kargo opens a pull request for every new build of its `main` branch, and merging it deploys. While one is open, newer builds wait; close it to skip that build. The chart is not updated by Kargo: change `chartRelease` in a pull request.
