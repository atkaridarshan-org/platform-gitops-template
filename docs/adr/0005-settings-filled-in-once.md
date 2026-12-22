# 0005: Settings are filled in once by a script

- Status: accepted
- Date: 2026-12-22
- Deciders: platform-team

## Context

The account number, region, domain, repo address and a few IDs from Terraform appear in about 35 files: hostnames, image addresses, role ARNs, alert links. They differ for everyone who uses this template. Argo CD applies the files as they are in Git, so something has to put the values in.

## Decision

The template holds tokens, which are capital names between double underscores. `scripts/configure.sh` replaces them with the values from `settings.env`, once, and the result is committed. After that it is an ordinary GitOps repo with no extra layer.

Argo CD can fill in values itself, but each way has a gap here:

| Alternative | Why not |
|---|---|
| Its [build variables](https://argo-cd.readthedocs.io/en/stable/user-guide/build-environment/) | A fixed list, such as the name and revision of the Application. Own values cannot be added. |
| An ApplicationSet with [labels on the cluster](https://argo-cd.readthedocs.io/en/stable/operator-manual/cluster-bootstrapping/) | Good for many clusters. It fills in Applications and their Helm values, but not plain manifests such as the Gateway and the Kargo pipelines. |
| Everything in one Helm chart | Kargo's and Alertmanager's own `{{ }}` and `${{ }}` would need escaping, and the files would be harder to read. |
| A [config management plugin](https://argo-cd.readthedocs.io/en/stable/operator-manual/config-management-plugins/) | Works for every file, but is one more trusted component inside Argo CD to run and update, and Git no longer shows what is deployed. |

## Consequences

- Git shows exactly what runs, and Kargo can change versions with ordinary commits.
- A later change of domain or account is a search and replace, reviewed like any other change.
- A copy does not follow the template. Improvements arrive as releases with notes, and are carried over by hand.
