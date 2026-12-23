# Developer portal

[Backstage](https://backstage.io) gives every service a page with its owner, docs, builds and deployments, and creates new services from templates. It is optional and takes the most work to set up, because the app has the organization's name built in. Install it once the rest of the platform works.

It runs in the prod cluster, because people depend on it. From there it also reads the non-prod cluster, so a service's page shows dev, staging and prod together. That access is read-only and cannot read Secrets.

With [one cluster](setup.md#one-cluster-instead-of-two), skip everything below that is marked **two clusters**.

## 1. Your own copy of the app

1. Fork [backstage](https://github.com/atkaridarshan-org/backstage) and [software-templates](https://github.com/atkaridarshan-org/software-templates). In both, replace `atkaridarshan-org` with your organization where it names your own repos: `git grep atkaridarshan-org` lists the places. The templates also expect a deployment repo named `platform-gitops`. Leave the "New project" template out of `templates/all.yaml`: it writes to folders that this repo does not have. [Add a project](add-a-project.md) by hand instead.
2. Add `backstage` to `images` in prod's `settings.tfvars` in your Terraform repo, and apply the `registry` stack.
3. Merge your changes to `main` in the fork, then push a version tag that does not exist yet, such as `v1.2.0`, so that a release image exists.

## 2. Access

1. Create the portal's [GitHub App](github-apps.md).
2. Give the portal a read-only Argo CD account, in each cluster. In the `argocd` stacks in your Terraform repo, add this to the module and apply it:

   ```hcl
   extra_values = [yamlencode({
     configs = {
       cm   = { "accounts.backstage" = "apiKey" }
       rbac = { "policy.csv" = "p, backstage, applications, get, */*, allow" }
     }
   })]
   ```

3. **Two clusters:** let the portal reach non-prod's Kubernetes API, which accepts only the addresses you list. With AWS access to prod, look up the addresses that prod's traffic comes from:

   ```bash
   aws ec2 describe-nat-gateways --filter Name=vpc-id,Values=<prod VPC ID> --query 'NatGateways[].NatGatewayAddresses[].PublicIp' --output text
   ```

   Add each one with `/32` to `api_allowed_cidrs` in non-prod's `settings.tfvars`, and apply its `cluster` stack.

## 3. Turn it on

```bash
cp -R optional/backstage/. .
git rm -rq optional
git add -A
scripts/validate.sh
```

In `apps/platform/prod/backstage/values.yaml`, set `image.tag` to the version you released, without the `v`. Open a pull request and merge it.

The namespace `platform-prod` appears in the prod cluster after the merge. Create the Secret there. The token comes from prod's Argo CD. `--core` makes it with your access to the cluster, so no Argo CD password is needed, and it expects `argocd` as the current namespace:

```bash
kubectl config set-context --current --namespace=argocd
kubectl -n platform-prod create secret generic backstage \
  --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 24)" \
  --from-literal=GITHUB_APP_ID=<app id> \
  --from-literal=GITHUB_APP_CLIENT_ID=<client id> \
  --from-literal=GITHUB_APP_CLIENT_SECRET=<client secret> \
  --from-file=GITHUB_APP_PRIVATE_KEY=<path to the .pem file> \
  --from-literal=ARGOCD_AUTH_TOKEN="$(argocd account generate-token --account backstage --core)"
```

**Two clusters:** add non-prod's side to the same Secret. First, with `kubectl` connected to **non-prod**:

```bash
kubectl config set-context --current --namespace=argocd
argocd_token=$(argocd account generate-token --account backstage --core)
cluster_url=$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')
cluster_ca=$(kubectl -n backstage get secret backstage-token -o jsonpath='{.data.ca\.crt}')
cluster_token=$(kubectl -n backstage get secret backstage-token -o jsonpath='{.data.token}' | base64 -d)
```

Then, in the same terminal, connect `kubectl` to **prod**:

```bash
kubectl -n platform-prod patch secret backstage --type merge --patch-file /dev/stdin <<EOF
stringData:
  NONPROD_ARGOCD_AUTH_TOKEN: "$argocd_token"
  NONPROD_CLUSTER_URL: "$cluster_url"
  NONPROD_CLUSTER_CA: "$cluster_ca"
  NONPROD_CLUSTER_TOKEN: "$cluster_token"
EOF
kubectl -n platform-prod rollout restart deployment backstage
```

The portal needs all four values. If dev and staging are missing later, look at the Argo CD tab first: it shows an error when either Argo CD does not answer.

Also give Kargo its Git access in the namespace `platform` in non-prod, as described in [GitHub Apps](github-apps.md#store-the-credentials).

## How it is updated

The portal has only prod. Kargo opens a pull request for every new release, and merging it deploys. While one is open, newer releases wait; close it to skip that release. The chart is not updated by Kargo: change `chartRelease` in a pull request.
