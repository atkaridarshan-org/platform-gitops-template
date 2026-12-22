# 0003: Metrics and logs are kept in the cluster

- Status: accepted
- Date: 2026-12-22
- Deciders: platform-team

## Context

Teams need to see whether a service is healthy and read its logs without access to the cluster. The volume is small, and a hosted service would add a cost and an account to manage.

## Decision

- **Prometheus, Alertmanager and Grafana** come from the `kube-prometheus-stack` chart. Its own rules cover Kubernetes. We add rules for workloads, containers, Argo CD and backups.
- **Loki stores logs and Grafana Alloy collects them.** Alloy comes from the same project as Loki and Grafana, and can later collect traces and metrics too. Promtail, the older collector for Loki, is no longer developed. Loki is read in Grafana, so metrics and logs are in one place. It indexes labels only, which makes it cheaper to run than a full-text search engine.
- **Both are kept for 7 days**, on one disk each.
- **Every alert of our own links to a runbook** in `docs/alert-runbooks.md`.
- **Dashboards belong in Git.** Grafana has no disk, so changes made in its UI are lost when it restarts.
- **Traffic, errors and response times are read from request logs.** Every service already writes them, so no service needs extra code. Real metrics are cheaper to query, so add them when a service gets busy.

## Consequences

- When the cluster is down, so is its monitoring. Something outside the cluster has to watch it before anyone depends on being woken up.
- Losing a disk loses that history. Move Loki to object storage before logs have to be kept.
- Everyone who can sign in to Grafana can read all logs, so services must not log secrets or personal data.
- Alerts have no receiver yet and are only visible in Alertmanager. Email and Slack are [prepared](../alert-notifications.md) but off.
