# Back up and restore a database

A CronJob dumps each database to S3 every night at 20:30 UTC. Backups are kept for 30 days. Both databases run in the prod cluster, so connect `kubectl` to it for everything below. A lost disk therefore costs at most one day of changes.

| Database | CronJob | Folder in the bucket |
|---|---|---|
| Bookstore prod | `bookstore-prod/bookstore-mongodb-backup` | `bookstore-mongodb/` |
| Developer portal, if installed | `platform-prod/backstage-postgres-backup` | `backstage-postgres/` |

The jobs can only add files. To list or download backups, use your own AWS access. In prod's folder in your Terraform repo, `terraform -chdir=backups output -raw bucket` prints the bucket name.

## Run a backup now

```bash
kubectl -n bookstore-prod create job backup-now --from=cronjob/bookstore-mongodb-backup
kubectl -n platform-prod create job backup-now --from=cronjob/backstage-postgres-backup
```

Delete the job afterwards with `kubectl -n <namespace> delete job backup-now`.

## Restore

Restoring replaces what is in the database. If the current data may still matter, run a backup first.

Download the backup you need:

```bash
aws s3 ls s3://<bucket>/<folder>/
aws s3 cp s3://<bucket>/<folder>/<file> .
```

### Bookstore

```bash
kubectl -n bookstore-prod exec -i bookstore-mongodb-0 -- sh -c \
  'mongorestore -u root -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --nsInclude "bookstore.*" --gzip --archive --drop' < <file>
```

### Developer portal

The portal must be stopped, because its databases are dropped and created again. Argo CD would start it again right away, so pause Argo CD too. Nothing deploys in the meantime.

```bash
kubectl -n argocd scale statefulset argocd-application-controller --replicas=0
kubectl -n platform-prod scale deployment backstage --replicas=0
kubectl -n platform-prod wait pod -l app.kubernetes.io/name=backstage --for=delete --timeout=2m

gunzip -c <file> | kubectl -n platform-prod exec -i backstage-postgres-0 -- psql -U backstage -d postgres

kubectl -n platform-prod scale deployment backstage --replicas=1
kubectl -n argocd scale statefulset argocd-application-controller --replicas=1
```

`psql` prints two errors about the role `backstage`: it cannot be dropped, and it already exists. Both are expected, because it is the user running the restore.
