# 0001: Repository layout and isolation between projects

- Status: accepted
- Date: 2026-12-22
- Deciders: platform-team

## Context

One repo describes everything in the cluster, for several projects. Adding a service has to be easy, including for a template that opens a pull request, and one project must not be able to affect another or the platform.

## Decision

- **One folder per service per environment.** An ApplicationSet finds every `apps/<project>/<environment>/<service>/config.yaml` and creates the Application. Adding a service means adding files, without editing shared ones. That includes its Kargo pipeline, one file per environment in `platform/delivery/`.
- **A new service gets its own Kargo pipeline.** A shared one, like the Bookstore backend and frontend have, only moves on when every image in it has a matching version, so a new service without a release would block the others.
- **Environments are folders on `main`, not branches.** Differences between environments can be read side by side, and a promotion is an ordinary commit.
- **One folder per cluster, one for what clusters share.** `clusters/<cluster>/` holds the add-on versions and everything that has the cluster's domain, network or roles in it. `platform/` holds the settings that are the same everywhere. A second cluster is then a second folder.
- **The chart release is pinned per environment**, separately from the image tag, so chart upgrades roll out in the same order as releases.
- **Charts are read from Git at a release tag**, because `helm-charts` is public and this needs no registry credentials.
- **Isolation has several layers.** Each project has an Argo CD project that limits it to its own namespaces and to a list of kinds. Its namespaces have a quota, the `restricted` pod security level and a default-deny network policy, all owned by the platform.
- **Secrets are excluded from project permissions**, so a Secret committed by mistake is refused instead of deployed.
- **Add-ons retry instead of being ordered.** Some need another add-on's CRDs or webhook. Retrying is simpler than maintaining an order, at the cost of some failed syncs on a new cluster.

## Consequences

- Values repeat between environments. That is deliberate: each file shows exactly what runs there.
- Egress is not restricted yet.
- MongoDB runs in the cluster with one replica. Prod is backed up every night ([ADR 0004](0004-nightly-database-dumps.md)), but it needs a managed or replicated database before it holds real data.
