# 0006: Prod has its own cluster and its own Argo CD

- Status: accepted
- Date: 2026-12-22
- Deciders: platform-team

## Context

With one cluster, dev, staging and prod share nodes, add-ons and one Argo CD. Namespaces and network policies keep the services apart, but a failed add-on or Kubernetes upgrade hits prod at the same time as dev, and there is no place to try one first.

## Decision

- **Two clusters:** `nonprod` for dev and staging, and `prod`. We recommend an AWS account for each, because an account is the strongest boundary AWS has.
- **One Argo CD per cluster.** Each reads its own folder under `clusters/` and manages only the cluster it runs in.
- **Kargo only in non-prod.** It promotes to prod with a pull request, which needs no access to the prod cluster. For prod it skips the step that starts a sync, and Argo CD there finds the merged commit by itself.
- **One image registry, in prod's account.** Prod must run the very image that was tested, so images are built and signed once. Non-prod may only pull. Prod therefore depends on nothing in non-prod.
- **Add-on versions are set per cluster**, so an upgrade can run in non-prod before prod gets it.

| Alternative | Why not |
|---|---|
| One Argo CD that manages both clusters | One place to look, but it needs admin access to prod from outside, and if it breaks, both clusters stop getting changes. It pays off with many clusters. |
| Kargo with an agent in prod | It could wait until prod is healthy. Kargo's docs call this setup "non-trivial", and it needs a connection from prod to non-prod. |
| Kargo and a registry in each cluster | Prod would run an image that was built or copied separately from the tested one. |
| One cluster for everything | About half the price, without the separation. It stays available as `SEPARATE_PROD=false`. |

## Consequences

- Two of everything to pay for and look at: load balancer, Argo CD, Grafana and logs.
- Kargo shows a prod promotion as done when its pull request is merged. Whether prod is healthy has to be checked in prod.
- The bootstrap files of the two clusters repeat each other. That is what lets their versions differ.
- Kargo's GitHub key is stored in non-prod and can write to this repo, including prod's files. Branch rules cannot limit it to a folder. If that becomes too much trust, prod's files move to a repo of their own, where Kargo may only open pull requests.
