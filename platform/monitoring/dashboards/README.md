# Dashboards

Each folder here is a folder in Grafana. Grafana loads the dashboards from ConfigMaps that Argo CD creates, so a change is live a few minutes after it is merged. They cannot be saved in the Grafana UI.

| Folder | Dashboard | Answers |
|---|---|---|
| `applications/` | Service overview | Is this service healthy in this environment? Traffic, errors, response time, resources and logs |
| `logs/` | Logs explorer | Where do these errors or this text show up? |
| `logs/` | Log pipeline | Are Alloy and Loki working, and which services log the most? |
| `platform/` | Platform health | Does the platform need attention? Alerts, sync status, backups, capacity |
| `platform/` | Argo CD | How is Argo CD itself doing? |
| `platform/` | Prometheus | Is Prometheus keeping up, and what fills its storage? |
| `kubernetes/` | Views: Global, Namespaces, Nodes, Pods | How are cluster resources used? Start at Global and drill down |
| `kubernetes/` | CoreDNS | Is DNS inside the cluster slow or failing? |

The 26 dashboards that come with the `kube-prometheus-stack` chart are turned off. They show mostly the same data as the views above, or things this cluster does not have. Add a dashboard only if it answers a question that none of these does.

Traffic, errors and response time come from the services' request logs, so a service needs no extra code for them. They work for every service that follows the [logging standard](https://github.com/atkaridarshan-org/.github/blob/main/docs/logging.md).

## Add or change a dashboard

1. Build it in Grafana and copy its JSON (Share or Export).
2. Save it in the folder it belongs to, and list the file in `kustomization.yaml`. Use the data source UIDs `prometheus` and `loki`.
3. Open a pull request.

## Taken from other projects

| File | Source | License |
|---|---|---|
| `platform/argocd.json` | [argoproj/argo-cd](https://github.com/argoproj/argo-cd/blob/master/examples/dashboard.json) | Apache-2.0 |
| `kubernetes/*.json`, `platform/prometheus.json` | [dotdc/grafana-dashboards-kubernetes](https://github.com/dotdc/grafana-dashboards-kubernetes) at `2437f16`, without the import settings | Apache-2.0 |

Do not edit these. To update one, replace the file with a newer version.
