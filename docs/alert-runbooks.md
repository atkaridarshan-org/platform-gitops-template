# 📕 Alert Runbooks

One entry per alert in [`platform/monitoring/config/`](../platform/monitoring/config). Each alert's `runbook_url` links to its heading here.

Alerts that come with the chart (`Kube*`, `Node*`, `Prometheus*`) link to the upstream [runbooks.prometheus-operator.dev](https://runbooks.prometheus-operator.dev/) instead.

## 📋 Overview

| Alert | Severity | Fires after | Inhibited by |
|---|---|---|---|
| [DeploymentFullyDown](#deploymentfullydown) | 🔴 critical | 5m | — |
| [DeploymentDegraded](#deploymentdegraded) | 🟡 warning | 15m | DeploymentFullyDown |
| [DeploymentRolloutStuck](#deploymentrolloutstuck) | 🟡 warning | 5m | — |
| [StatefulSetFullyUnavailable](#statefulsetfullyunavailable) | 🔴 critical | 5m | — |
| [StatefulSetReplicasNotReady](#statefulsetreplicasnotready) | 🟡 warning | 10m | StatefulSetFullyUnavailable |
| [BackupMissing](#backupmissing) | 🔴 critical | 36h without a backup | — |
| [LogsLost](#logslost) | 🟡 warning | 15m | — |
| [ContainerOOMKilled](#containeroomkilled) | 🔴 critical | immediately | — |
| [ContainerMemoryNearLimit](#containermemorynearlimit) | 🟡 warning | 15m | — |
| [ContainerHighCPUThrottling](#containerhighcputhrottling) | 🟡 warning | 20m | — |
| [ArgoCDAppDegraded](#argocdappdegraded) | 🔴 critical | 5m | ArgoCDAppSyncFailed |
| [ArgoCDAppSyncFailed](#argocdappsyncfailed) | 🔴 critical | 5m | — |
| [ArgoCDAppSyncStuck](#argocdappsyncstuck) | 🟡 warning | 20m | — |
| [ArgoCDAppUnhealthy](#argocdappunhealthy) | 🟡 warning | 20m | — |
| [ArgoCDControllerDown](#argocdcontrollerdown) | 🔴 critical | 5m | — |

A 🔴 critical alert also inhibits a 🟡 warning of the same name in the same namespace.

---

## 🚀 Deployments

### DeploymentFullyDown

🔴 **critical** · fires after 5m without an available replica · Deployment not paused

No replica is available. The service is unreachable.

**Check**

```bash
kubectl get pods -n <namespace>
kubectl describe pod -n <namespace> <pod>
kubectl logs -n <namespace> <pod> --previous
```

**Usual causes**

- Unpullable image
- Failing readiness probe
- Startup crash (bad config or missing secret)
- Nothing schedulable

**Fix**

If a new version caused it, revert the commit in this repo that changed `image.tag` or `chartRelease`. Do not use `kubectl rollout undo`: Argo CD puts the broken version back. If Kargo made the commit, first [hold back the version](../README.md#common-tasks).

### DeploymentDegraded

🟡 **warning** · fires after 15m · more than 25% of the wanted replicas missing · inhibited by `DeploymentFullyDown`

The service is up with reduced capacity. The extra pod of a rollout does not count.

**Check**

Compare failing pods against healthy ones:

```bash
kubectl get pods -n <namespace> -o wide
```

**Usual causes**

- A bad node
- A PVC pinned to one AZ
- An unsatisfiable anti-affinity rule

**Fix**

If every failure is on one node, cordon it: `kubectl cordon <node>`.

### DeploymentRolloutStuck

🟡 **warning** · fires 5m after Kubernetes gives up waiting for new pods (by default after 10m)

A new version was deployed, but its pods do not become ready. The old pods keep serving.

**Check**

Look at the new pod, which is the one that is not ready:

```bash
kubectl get pods -n <namespace>
kubectl describe pod -n <namespace> <new-pod>
kubectl logs -n <namespace> <new-pod>
```

**Usual causes**

The same as for [DeploymentFullyDown](#deploymentfullydown).

**Fix**

Fix the new version, or go back to the previous one as described under [DeploymentFullyDown](#deploymentfullydown).

---

## 🗄️ StatefulSets

### StatefulSetFullyUnavailable

🔴 **critical** · fires after 5m · zero ready replicas

Typically a database or message broker. Expect knock-on failures in whatever depends on it.

**Check**

Pods start **in order**, so diagnose the lowest-ordinal pod first, and check storage before blaming the app:

```bash
kubectl get pvc -n <namespace>
kubectl describe pod -n <namespace> <statefulset>-0
```

**Usual causes**

- Unbindable PVC (wrong StorageClass, AZ mismatch)
- Failing readiness probe on `-0`, which blocks the rest

### StatefulSetReplicasNotReady

🟡 **warning** · fires after 10m · some but not all replicas ready · inhibited by `StatefulSetFullyUnavailable`

For quorum services, losing a majority stops writes even while some pods look up.

**Check**

```bash
kubectl get pods -n <namespace> -l <statefulset-selector>
kubectl describe pod -n <namespace> <not-ready-pod>
```

---

## 📦 Containers

### ContainerOOMKilled

🔴 **critical** · fires immediately · OOM kill in the last 10m

The event is instantaneous, so there is no `for:` delay.

**Check**

```bash
kubectl describe pod -n <namespace> <pod>   # Last State: Terminated, Reason: OOMKilled
```

Compare the limit against actual usage in Grafana over 7 days, which is as long as metrics are kept:

```promql
max_over_time(container_memory_working_set_bytes{container="<name>"}[7d])
```

**Fix**

- **Limit too low**: raise it to the observed peak.
- **Leak** (usage climbs and never plateaus): fix the leak. Raising the limit only delays the kill.

### ContainerMemoryNearLimit

🟡 **warning** · fires after 15m · working set above 90% of the limit

`ContainerOOMKilled` is likely next.

**Check**

Containers closest to their limit, worst first:

```promql
topk(10,
  container_memory_working_set_bytes{container!=""}
  / on(namespace, pod, container)
  kube_pod_container_resource_limits{resource="memory"}
)
```

### ContainerHighCPUThrottling

🟡 **warning** · fires after 20m · more than 50% of CPU periods throttled

The container is being slowed by its own limit, so latency will be visibly bad.

**Check**

CPU p95 in Grafana, ignoring the first 5m after start so startup bursts don't skew it.

**Fix**

Raise or remove the CPU limit. A limit is a throttle, not a safety net: the request already guarantees the share, so don't reserve the startup burst permanently.

---

## 🔄 ArgoCD

Highest-signal alerts in this set: broken ArgoCD blocks deploys for everyone.

### ArgoCDAppDegraded

🔴 **critical** · fires after 5m · health `Degraded` · inhibited by `ArgoCDAppSyncFailed`

The app synced, but the resulting workload is unhealthy.

**Check**

Pods in the target namespace. The Deployment and StatefulSet entries above apply.

### ArgoCDAppSyncFailed

🔴 **critical** · fires after 5m · `Degraded` **and** `OutOfSync`

A sync ran and left the app broken.

**Check**

Last Sync → Result in the ArgoCD UI.

**Usual causes**

- Invalid manifest
- Missing CRD
- Admission webhook rejection (for example a Kyverno policy)

**Fix**

Fix in git and re-sync. Don't hand-edit the live resource: ArgoCD reverts it.

### ArgoCDAppSyncStuck

🟡 **warning** · fires after 20m · `Progressing` and not `Synced`

Not failed, but not converging, and it blocks later syncs.

**Check**

The ArgoCD UI shows which resource is still progressing.

### ArgoCDAppUnhealthy

🟡 **warning** · fires after 20m · health `Missing` or `Unknown`

- `Missing`: someone usually deleted a live resource by hand.
- `Unknown`: often a referenced CRD isn't installed.

### ArgoCDControllerDown

🔴 **critical** · fires after 5m · no `argocd_app_info` series

> [!WARNING]
> Every other ArgoCD alert is blind while this one fires, because they all read the same metric.

It uses `absent()` rather than `up == 0` deliberately: a deleted PodMonitor or renamed job label produces no series, and `up == 0` can't fire on a series that doesn't exist.

**Check**

The controller pod first. If it's healthy, the metrics pipeline is at fault:

```promql
count by (job) (up)
```

Compare the job label against the PodMonitor in [`argocd-metrics.yaml`](../platform/monitoring/config/argocd-metrics.yaml).

---

## 💾 Backups

### BackupMissing

🔴 **critical** · fires when a `*-backup` CronJob has not succeeded for 36h

Users notice nothing yet, but a lost disk would now cost more than a day of data.

**Check**

```bash
kubectl -n <namespace> get jobs
kubectl -n <namespace> logs job/<job> -c dump
kubectl -n <namespace> logs job/<job> -c upload
```

**Usual causes**

- `dump` fails: the database is down, or its password Secret changed
- `upload` fails with `AccessDenied`: the role on the service account or the bucket name changed

**Fix**

Fix the cause, then run a backup by hand; see [restore-database.md](restore-database.md).

---

## 📜 Logs

### LogsLost

🟡 **warning** · fires after 15m of dropped log lines

Services keep running, but some of their logs will be missing in Grafana.

**Check**

Open the Log pipeline dashboard, then:

```bash
kubectl -n logging get pods
kubectl -n logging logs -l app.kubernetes.io/name=alloy -c alloy | grep level=error
```

**Usual causes**

- `ingester_error`: Loki refused the lines, usually because they are too old, as after a long outage
- `rate_limited`: one service suddenly logs far more than usual
- Loki is down or its disk is full

**Fix**

Quiet the service that logs too much, or make Loki's disk larger in `platform/logging/loki-values.yaml`.
