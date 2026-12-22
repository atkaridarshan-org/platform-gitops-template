# 0004: Databases are dumped to S3 every night

- Status: accepted
- Date: 2026-12-22
- Deciders: platform-team

## Context

Bookstore's MongoDB and the portal's PostgreSQL each run as one replica on one disk. Losing the disk, or deleting data by mistake, would lose everything.

## Decision

- **A CronJob per database** runs the database's own dump tool and uploads the file to S3. No operator or backup product to run and upgrade.
- **Dumps instead of disk snapshots.** A dump can be restored into any cluster or a managed database, and it can be tested on a laptop.
- **Write-only access.** Each job's AWS role can add files to its own folder. It cannot read, list or delete, so a compromised job cannot leak or destroy earlier backups. The bucket also keeps old versions.
- **The bucket has its own Terraform stack**, so removing the cluster keeps the backups. Files are deleted after 30 days.
- **`BackupMissing` fires after 36 hours** without a successful backup.
- **Only prod and the optional portal are backed up.** Dev and staging hold test data.

## Consequences

- Up to one day of changes can be lost. A database that cannot accept that needs point-in-time recovery, which a managed database offers.
- Restoring is done by hand, following `docs/restore-database.md`. Both restores were tested against empty databases when this was introduced. Repeat that after a major database upgrade.
- A dump must fit in the job's 2 GiB scratch folder, so this suits small databases only.
