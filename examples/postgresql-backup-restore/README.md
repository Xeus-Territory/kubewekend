# PostgreSQL backup and restore with object storage

A database is only as safe as the last backup you have **restored**. This example backs up a CloudNativePG PostgreSQL cluster to the S3-compatible store of Kubewekend (Garage or SeaweedFS), then brings the data back in two ways: to a point in time just before a mistake, and after the whole cluster is lost.

Suggested time: 45 minutes. It was run end to end on Kind (Kubernetes v1.36.4) with both stores: CloudNativePG operator 1.31.0, Barman Cloud Plugin v0.16.0, Garage chart 0.10.8 (Garage v2.6.0) and SeaweedFS chart 4.57.0.

**Table of Content**
- [PostgreSQL backup and restore with object storage](#postgresql-backup-and-restore-with-object-storage)
  - [How it works](#how-it-works)
  - [What is in this folder](#what-is-in-this-folder)
  - [Before you start](#before-you-start)
    - [Install the Barman Cloud Plugin](#install-the-barman-cloud-plugin)
  - [Part 1: back up](#part-1-back-up)
    - [1. A bucket and a key](#1-a-bucket-and-a-key)
    - [2. The object store](#2-the-object-store)
    - [3. The database, with WAL archiving](#3-the-database-with-wal-archiving)
    - [4. A base backup](#4-a-base-backup)
    - [5. A schedule](#5-a-schedule)
  - [Part 2: restore](#part-2-restore)
    - [A mistake, and a point in time](#a-mistake-and-a-point-in-time)
    - [A lost cluster](#a-lost-cluster)
    - [Switch the application](#switch-the-application)
  - [Clean up](#clean-up)
  - [What you may notice](#what-you-may-notice)
  - [Troubleshooting](#troubleshooting)
  - [Learn more](#learn-more)

## How it works

A PostgreSQL backup has two halves, and you need both for a point-in-time restore:

| Half | What it is | Who writes it |
|------|------------|---------------|
| **Base backup** | A copy of the data files at one moment | A `Backup`, on demand or from a `ScheduledBackup` |
| **WAL archive** | Every change since, as a stream of small log files | The cluster itself, continuously, after you enable it |

To restore, PostgreSQL starts from a base backup and replays the WAL up to the moment you ask for. The newest moment is the last archived WAL file. Any earlier moment works as well, as long as it is after the base backup.

CloudNativePG does the copying through the **Barman Cloud Plugin**. These are the resources you meet:

| Resource | Kind | Role |
|----------|------|------|
| `backup-store` | `ObjectStore` | Where the bucket is and which Secret holds the keys |
| `shop-db` | `Cluster` | The database. Its `plugins` section turns on WAL archiving to `backup-store` |
| `shop-db-first` | `Backup` | One base backup, on demand |
| `shop-db-daily` | `ScheduledBackup` | The same, on a schedule |
| `shop-db-pitr`, `shop-db-restore` | `Cluster` | New clusters that start from the backup instead of from empty |

A restore never overwrites a running cluster. It always creates a **new** cluster from the store, so the original stays untouched until you decide to switch.

## What is in this folder

| File | What it is |
|------|------------|
| `manifests/objectstore-garage.yaml` | The `ObjectStore` for Garage |
| `manifests/objectstore-seaweedfs.yaml` | The `ObjectStore` for SeaweedFS |
| `manifests/cluster-source.yaml` | The database to protect, with WAL archiving on |
| `manifests/backup.yaml` | An on-demand base backup |
| `manifests/scheduledbackup.yaml` | A daily backup |
| `manifests/cluster-restore-pitr.yaml` | A restore to a point in time (it has a `__TARGET_TIME__` placeholder) |
| `manifests/cluster-restore.yaml` | A restore of the latest state |
| `sql/seed.sql` | A small `orders` table with 5 rows |

Run the commands from this folder.

## Before you start

You need three utilities, cert-manager (the plugin needs it), an object store and the PostgreSQL operator. Set these in `ansible/inventories/host_vars/master.yaml`:

```yaml
utilities:
  objectStorage:
    enable: true
    type: "garage"        # garage | seaweedfs: this example works with both
  operator:
    enable: true
    postgresql:
      enable: true
```

Then install them (`<distribution>` is `kind`, `k3s` or `rke2`):

```bash
./scripts/setup.sh <distribution> utils certmanager object_storage operator
```

Read [Object storage](../../docs/utilities/object-storage.md) if you want to know how the two stores differ, and [Operators](../../docs/utilities/operator.md) for the operator. The demo cluster of the operator is not needed here.

### Install the Barman Cloud Plugin

The plugin is a separate small deployment. It must live in the **same namespace as the operator** (`cnpg-system`) and needs CloudNativePG 1.30 or newer plus cert-manager. Install the pinned release:

```bash
kubectl apply -f https://github.com/cloudnative-pg/plugin-barman-cloud/releases/download/v0.16.0/manifest.yaml
kubectl rollout status deployment/barman-cloud -n cnpg-system
kubectl get crd objectstores.barmancloud.cnpg.io
```

Each PostgreSQL pod of a cluster that uses the plugin gets one extra container (`plugin-barman-cloud`), so the pod shows `2/2` ready.

## Part 1: back up

### 1. A bucket and a key

Pick the commands for your store. Both end with a bucket named `pg-backups` and an access key that can write to it.

**Garage** creates neither a key nor a bucket for you. Create them, and note the Key ID and the Secret key that the first command prints:

```bash
kubectl exec -n garage garage-0 -- /garage key create backup-key
kubectl exec -n garage garage-0 -- /garage bucket create pg-backups
kubectl exec -n garage garage-0 -- /garage bucket allow pg-backups --read --write --owner --key backup-key
```

**SeaweedFS** already has the `admin` key from `master.yaml` (`admin` / `kubewekend` by default). Create the bucket with a short-lived pod that has the AWS CLI:

```bash
kubectl run awscli -n seaweedfs --rm -i --restart=Never --image=amazon/aws-cli \
  --env AWS_ACCESS_KEY_ID=admin --env AWS_SECRET_ACCESS_KEY=kubewekend --env AWS_DEFAULT_REGION=us-east-1 \
  --command -- aws --endpoint-url http://seaweedfs-s3.seaweedfs.svc.cluster.local:8333 s3 mb s3://pg-backups
```

Store the key in a Secret next to the database. The `ObjectStore` reads the three keys of it. Use the Garage Key ID and Secret key, or the SeaweedFS `admin` pair:

```bash
kubectl create namespace postgresql-demo --dry-run=client -o yaml | kubectl apply -f -

# Garage: region is "garage". SeaweedFS: use any region, for example us-east-1.
kubectl create secret generic s3-credentials -n postgresql-demo \
  --from-literal=ACCESS_KEY_ID='<Key ID, or admin>' \
  --from-literal=ACCESS_SECRET_KEY='<Secret key, or kubewekend>' \
  --from-literal=REGION='garage'
```

> [!NOTE]
>
> The `read` key of SeaweedFS can only read and list, so it cannot be used for backups. A backup needs a key that can write.

### 2. The object store

Apply the file for your store. They differ only in `endpointURL`, which is the in-cluster address of the S3 gateway:

| Store | `endpointURL` |
|-------|---------------|
| Garage | `http://garage.garage.svc.cluster.local:3900` |
| SeaweedFS | `http://seaweedfs-s3.seaweedfs.svc.cluster.local:8333` |

```bash
kubectl apply -f manifests/objectstore-garage.yaml        # or objectstore-seaweedfs.yaml
```

```yaml
apiVersion: barmancloud.cnpg.io/v1
kind: ObjectStore
metadata:
  name: backup-store
  namespace: postgresql-demo
spec:
  retentionPolicy: "7d"
  configuration:
    destinationPath: s3://pg-backups/
    endpointURL: http://garage.garage.svc.cluster.local:3900
    s3Credentials:
      accessKeyId:
        name: s3-credentials
        key: ACCESS_KEY_ID
      secretAccessKey:
        name: s3-credentials
        key: ACCESS_SECRET_KEY
      region:
        name: s3-credentials
        key: REGION
    wal:
      compression: gzip
```

`retentionPolicy: "7d"` tells the plugin to remove backups and WAL files older than seven days (this is what the plugin documents: the lab did not run long enough to see a deletion). The `ObjectStore` must be in the same namespace as the cluster that uses it.

### 3. The database, with WAL archiving

```bash
kubectl apply -f manifests/cluster-source.yaml
kubectl wait --for=condition=Ready cluster/shop-db -n postgresql-demo --timeout=300s
```

The only difference from a plain demo cluster is the `plugins` section. `isWALArchiver: true` makes PostgreSQL send every WAL file to the store:

```yaml
  plugins:
    - name: barman-cloud.cloudnative-pg.io
      isWALArchiver: true
      parameters:
        barmanObjectName: backup-store
```

Load some data and check that WAL files leave the cluster:

```bash
kubectl exec -i -n postgresql-demo shop-db-1 -c postgres -- psql -d shop < sql/seed.sql
kubectl exec -n postgresql-demo shop-db-1 -c postgres -- psql -Atc \
  "select last_archived_wal, failed_count from pg_stat_archiver"
```

```text
000000010000000000000001|0
```

A name in the first column and `0` failures mean the store accepted the first WAL file.

### 4. A base backup

```bash
kubectl apply -f manifests/backup.yaml
kubectl get backup -n postgresql-demo -w
```

```text
NAME            AGE   CLUSTER   METHOD   PHASE       ERROR
shop-db-first   16s   shop-db   plugin   completed
```

It took about 15 seconds for an almost empty database. The bucket now holds the base backup and the first WAL files.

### 5. A schedule

A single backup is not a plan. A `ScheduledBackup` takes one on a schedule. The schedule has **six** fields, and the first one is seconds:

```bash
kubectl apply -f manifests/scheduledbackup.yaml
kubectl get scheduledbackup,backup -n postgresql-demo
```

`immediate: true` takes a backup as soon as the resource is created, so you see it work at once. Each run creates a `Backup` named after the schedule and the time, such as `shop-db-daily-20261215085313`.

> [!NOTE]
>
> **Size the store.** After two base backups of an almost empty database, Garage held 66 MiB (a PostgreSQL base backup of an empty database is about 35 MB). The default Garage data volume in `master.yaml` is `100Mi`. On Kind the `standard` storage class does not enforce the size, so nothing breaks there, but on a class that does (Longhorn) the volume fills up after a few backups. Raise `objectStorage.garage.persistence.dataSize` before you keep backups for days.

## Part 2: restore

Both restores create a **new** cluster. They use the same two ideas: `bootstrap.recovery` says "start from a backup instead of from empty", and `externalClusters` says which `ObjectStore` and which `serverName` hold it. `serverName` is the name of the cluster that wrote the backup (`shop-db`).

### A mistake, and a point in time

Add three orders that exist only in the WAL (after the base backup), and note the time:

```bash
kubectl exec -n postgresql-demo shop-db-1 -c postgres -- psql -d shop -c \
  "insert into orders (item) values ('monitor'), ('mouse'), ('cable')"

TARGET=$(kubectl exec -n postgresql-demo shop-db-1 -c postgres -- psql -d shop -Atc \
  "select to_char(now() at time zone 'UTC', 'YYYY-MM-DD HH24:MI:SS.US') || '+00'")
echo "$TARGET"
```

Now the mistake. Someone runs a `DELETE` without a `WHERE`:

```bash
kubectl exec -n postgresql-demo shop-db-1 -c postgres -- psql -d shop -c "delete from orders"
```

Make PostgreSQL close the current WAL file, so it is archived now and not when it fills up, and check that it was:

```bash
kubectl exec -n postgresql-demo shop-db-1 -c postgres -- psql -d shop -c "select pg_switch_wal()"
kubectl exec -n postgresql-demo shop-db-1 -c postgres -- psql -Atc \
  "select last_archived_wal, failed_count from pg_stat_archiver"
```

Restore to the moment before the `DELETE`. The manifest has a placeholder for the time, so substitute it as you apply:

```bash
sed "s|__TARGET_TIME__|$TARGET|" manifests/cluster-restore-pitr.yaml | kubectl apply -f -
kubectl wait --for=condition=Ready cluster/shop-db-pitr -n postgresql-demo --timeout=400s
```

The part that matters in `cluster-restore-pitr.yaml`:

```yaml
  bootstrap:
    recovery:
      source: shop-db-backup
      database: shop
      owner: app
      recoveryTarget:
        targetTime: "2026-12-15 08:51:53.538447+00"     # your $TARGET
  externalClusters:
    - name: shop-db-backup
      plugin:
        name: barman-cloud.cloudnative-pg.io
        parameters:
          barmanObjectName: backup-store
          serverName: shop-db
```

Check the result, and compare it with the cluster that still has the mistake:

```bash
kubectl exec -n postgresql-demo shop-db-pitr-1 -c postgres -- psql -d shop -Atc \
  "select count(*), string_agg(item, ',' order by id) from orders"
kubectl exec -n postgresql-demo shop-db-1 -c postgres -- psql -d shop -Atc "select count(*) from orders"
```

```text
8|book,pen,lamp,desk,chair,monitor,mouse,cable      <- shop-db-pitr: 5 from the backup + 3 from the WAL
0                                                    <- shop-db: the mistake
```

The five original rows come from the base backup and the three new ones from WAL replay. The `DELETE` is after the target time, so it is not replayed.

### A lost cluster

Now the worse case: the cluster and its volume are gone. Delete the source (the volume goes with it, and the backups stay in the bucket):

```bash
kubectl delete scheduledbackup shop-db-daily -n postgresql-demo
kubectl delete cluster shop-db -n postgresql-demo
```

Restore the **latest** state. This is `cluster-restore.yaml`: the same recovery, without a target, and with a `plugins` section so the new cluster keeps archiving:

```bash
kubectl apply -f manifests/cluster-restore.yaml
kubectl wait --for=condition=Ready cluster/shop-db-restore -n postgresql-demo --timeout=400s
kubectl exec -n postgresql-demo shop-db-restore-1 -c postgres -- psql -d shop -Atc "select count(*) from orders"
```

```text
0
```

The answer is `0`, and that is correct: the latest state includes the `DELETE`. It is why point-in-time recovery exists. For a real disaster this is what you want, and for a mistake you use `recoveryTarget` as above.

> [!NOTE]
>
> The restored cluster archives under its **own** name (`shop-db-restore`) in the same bucket, so it never overwrites the history of `shop-db`.

### Switch the application

The restored cluster has its own Services and its own credentials, created from the backup:

```bash
kubectl get svc,secret -n postgresql-demo | grep shop-db-restore
```

Point the application at `shop-db-restore-rw` and the Secret `shop-db-restore-app`. Take a new base backup of the restored cluster (create a `Backup` or a `ScheduledBackup` for `shop-db-restore`), because the old backups belong to `shop-db`.

## Clean up

```bash
kubectl delete cluster shop-db shop-db-pitr shop-db-restore -n postgresql-demo --ignore-not-found
kubectl delete backup,scheduledbackup --all -n postgresql-demo
kubectl delete objectstore backup-store -n postgresql-demo
kubectl delete secret s3-credentials -n postgresql-demo
```

Deleting a `Backup` resource does not delete anything in the bucket (the bucket held the same 10 objects before and after). Remove the bucket contents with the S3 client of your store if you want the space back.

## What you may notice

These are normal, and they were all seen while testing this example:

| What you see | What it means |
|--------------|---------------|
| `ERROR: WAL file 00000002.history for server shop-db does not exist` in the plugin log during a restore | Recovery asks for the next WAL file until there is no more. It is the end of the replay, not a failure |
| `failed_count` in `pg_stat_archiver` is `3` on a freshly restored cluster | A few archive attempts failed while the cluster was starting. Check that `last_archived_wal` keeps moving on, and that `failed_count` stops growing |
| The pod shows `2/2` | The second container is the plugin sidecar |
| The new cluster takes a minute or two | It copies the base backup and replays the WAL before it accepts connections |

## Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `no matches for kind "ObjectStore"` | The plugin is not installed | Install it as shown in [Before you start](#install-the-barman-cloud-plugin) |
| On **Garage**: `failed_count` grows, and the plugin log says `AccessDenied ... CreateBucket ... is not allowed to create buckets` | The bucket named in `destinationPath` does not exist (the plugin then tries to create it), or the key has no access to it | Create the bucket and `garage bucket allow` the key, then check the name in `destinationPath` |
| On **SeaweedFS**: everything works, but `pg-backups` stays empty | SeaweedFS creates a bucket on the first write, so a typo in `destinationPath` silently makes a new bucket | `aws s3 ls` on the store, and compare the bucket name with the one you created |
| `kubectl logs <pod> -c plugin-barman-cloud` shows `exit status 4` or `exit status 1` | The call to the store failed | Read the `ERROR` line just above it: it carries the store's own message |
| A `Backup` has phase `failed` and `rpc error: code = Unknown desc = exit status 1` | Same cause as above: the store refused the request | Check the plugin log of the primary pod, then the Secret and the bucket |
| The restore Cluster says `Cluster is unrecoverable and needs manual intervention`, and the `bootstrap-instance` log says `no target backup found` | The recovery target is **before** the oldest base backup (tested with a time in 2020) | Delete the Cluster, then restore with a later time |
| `__TARGET_TIME__` in the restored Cluster | The placeholder was not substituted | Apply it through the `sed` command |
| The store fills up | Base backups plus WAL | Raise the volume of the store, and shorten `retentionPolicy` |

## Learn more

- [Barman Cloud Plugin documentation](https://cloudnative-pg.io/plugin-barman-cloud/docs/intro/)
- [CloudNativePG: recovery](https://cloudnative-pg.io/documentation/current/recovery/)
- Next: use the same cluster for [more than tables](../postgresql-beyond-tables/README.md)
