# GitHub Apps

The platform reaches GitHub through GitHub Apps, one per tool. Two are needed from the start, and the third only for the optional [developer portal](backstage.md). An App belongs to the organization instead of a person, gets only the permissions listed here, and uses tokens that expire after an hour. Creating one needs an organization owner.

## Which Apps, and what they may do

| App | Used for | Repository permissions | Organization permissions | Installed on |
|---|---|---|---|---|
| `<org>-argocd` | Reading what should run | Contents: read | None | `platform-gitops` only |
| `<org>-kargo` | Committing new versions and opening pull requests | Contents: write, Pull requests: write | None | `platform-gitops` only |
| `<org>-backstage` | Finding services, signing people in, running templates | Contents, Pull requests, Administration, Workflows: write. Actions, Commit statuses: read | Members: read | All repositories |

GitHub adds Metadata: read to every App by itself.

An App has its permissions on every repo it is installed on. That is why Argo CD and Kargo get one repo: a leaked Kargo key must not be able to push code to the others. It can still change this repo, including what prod runs, so treat it as a prod credential although it is stored in non-prod. The chart in `helm-charts` is public, so neither needs access to it. The portal needs all repositories, because it finds services by looking in each one and its templates create new ones.

## Create an App

1. In the organization, open **Settings > Developer settings > GitHub Apps > New GitHub App**.
2. Enter a name. It must be unique on all of GitHub and at most 34 characters. The homepage URL can be the organization's page.
3. Under **Webhook**, turn off **Active**. Nothing here listens for webhooks.
4. Only for the portal: set the **Callback URL** to `https://backstage.<prod domain>/api/auth/github/handler/frame`.
5. Choose the permissions from the table above and leave the rest at **No access**.
6. Keep **Only on this account** and create the App.
7. Write down the **App ID**. For the portal, also write down the **Client ID** and generate a **client secret**, which is shown once.
8. Generate a **private key**. The browser downloads a `.pem` file, and GitHub keeps no copy. Store it in a password manager.
9. Open **Install App**, install it on the organization, and choose **Only select repositories** with `platform-gitops`, or **All repositories** for the portal.
10. The page you land on ends in `/settings/installations/<number>`. That number is the **installation ID**. You find it again under the organization's **Settings > GitHub Apps > Configure**.

## Store the credentials

Each command reads the key from the downloaded file, so the key never appears on screen. The namespaces must exist.

Argo CD, in each cluster. Generate a private key for each, so that one can be replaced without the other:

```bash
kubectl -n argocd create secret generic platform-gitops-repo \
  --from-literal=type=git \
  --from-literal=url=https://github.com/__GITHUB_ORG__/__GITOPS_REPO__.git \
  --from-literal=githubAppID=<app id> \
  --from-literal=githubAppInstallationID=<installation id> \
  --from-file=githubAppPrivateKey=<path to the .pem file>
kubectl -n argocd label secret platform-gitops-repo argocd.argoproj.io/secret-type=repository
```

Kargo, in non-prod, once for each Kargo project (`bookstore`, and `platform` if you use the portal), because a Kargo project reads only its own namespace:

```bash
project=bookstore
kubectl -n $project create secret generic platform-gitops \
  --from-literal=repoURL=https://github.com/__GITHUB_ORG__/__GITOPS_REPO__.git \
  --from-literal=githubAppID=<app id> \
  --from-literal=githubAppInstallationID=<installation id> \
  --from-file=githubAppPrivateKey=<path to the .pem file>
kubectl -n $project label secret platform-gitops kargo.akuity.io/cred-type=git
```

The portal's App goes in the `backstage` Secret, together with its other settings. See [Developer portal](backstage.md).

## Check that it works

| App | Check |
|---|---|
| Argo CD | `kubectl -n argocd get application root` shows `Synced` |
| Kargo | The next promotion gets past its `git-clone` step |
| Portal | You can sign in, and the catalog lists the org's services within 30 minutes |

To see what an App really has, as an organization owner:

```bash
gh api orgs/<org>/installations --jq '.installations[] | {app_slug, repository_selection, permissions}'
```

## Change permissions

Edit the permissions in the App's settings. GitHub then asks an organization owner to accept them, under **Settings > GitHub Apps**. Until someone does, the App keeps its old permissions. Tokens made before the change also keep the old ones, for up to an hour.

## Replace a key

Do this when a key may have leaked, or when someone who had it leaves. An App can have more than one key, so nothing stops working in between.

1. Generate another private key in the App's settings.
2. Put it in the Secret. For Argo CD, and for Kargo in each of its project namespaces:

   ```bash
   kubectl -n <namespace> patch secret <name> --type merge \
     -p "$(jq -n --rawfile key <path to the .pem file> '{stringData: {githubAppPrivateKey: $key}}')"
   ```

   For the portal the key is called `GITHUB_APP_PRIVATE_KEY`, in the Secret `backstage` in `platform-prod`. The portal reads it only at startup, so restart it: `kubectl -n platform-prod rollout restart deployment backstage`.
3. Check that it works, as above.
4. Delete the old key on GitHub. If it leaked, do this first and accept a short interruption: generate the new key, delete the old one, then update the Secret.
