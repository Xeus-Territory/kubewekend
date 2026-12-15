---
title: Operators
description: "Create PostgreSQL and OpenSearch clusters on demand with Kubernetes operators: CloudNativePG and the OpenSearch operator, with clusters, databases, users and roles as plain manifests."
parent: Utilities
nav_order: 6
---

# Operators: PostgreSQL and OpenSearch on demand
{: .no_toc }

Install the CloudNativePG and OpenSearch operators once, then create clusters, databases, users and roles by applying small manifests.
{: .fs-5 .fw-300 }

1. TOC
{:toc}

## What an operator does

A database is more than a container. It needs replicas, failover, passwords, certificates, storage and upgrades. An **operator** is a controller that knows how to do all of that. It adds new resource kinds to Kubernetes (custom resources), and then runs a loop: read what you declared, compare it with what exists, fix the difference.

| You apply | The operator creates and keeps alive |
|-----------|--------------------------------------|
| A `Cluster` (PostgreSQL) | Pods, PVCs, Services for read-write and read-only access, a Secret with the app password |
| An `OpenSearchCluster` | StatefulSets, PVCs, generated TLS certificates, Services, a Secret with the admin password |
| A `Database`, `OpensearchUser`, ... | The database, user or role **inside** the running cluster |

That last row is the "dynamic" part. You do not open `psql` or call the OpenSearch security API: you change a manifest, apply it, and the operator makes the cluster match. Delete the manifest, and the operator cleans up (see the reclaim policy below).

## Install the operators

Enable the `operator` tag and pick the operators in `master.yaml`:

```yaml
utilities:
  operator:
    enable: true
    postgresql:
      enable: true       # CloudNativePG, namespace cnpg-system
    opensearch:
      enable: true       # OpenSearch operator, namespace opensearch
```

The OpenSearch operator creates its admission webhook certificate with cert-manager, so install that first:

```bash
./scripts/setup.sh k3s utils certmanager operator
```

Check that the operators and their custom resources are there:

```bash
kubectl get pods -n cnpg-system
kubectl get pods -n opensearch
kubectl get crd | grep -E "cnpg.io|opensearch.org"
```

> [!NOTE]
>
> With `demo.enable: true` under each operator, the playbook also applies one small demo cluster for you. See [Operator demo clusters]({% link docs/utilities/index.md %}#operator-demo-clusters). The rest of this page is what you do yourself, once the operators run.

## PostgreSQL with CloudNativePG

### Create a cluster

Create a namespace and apply a `Cluster`. This one has three instances (one primary, two replicas) with synchronous replication, and it stays small:

```bash
kubectl create namespace postgresql-demo --dry-run=client -o yaml | kubectl apply -f -
```

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: orders
  namespace: postgresql-demo
spec:
  instances: 3
  imageName: ghcr.io/cloudnative-pg/postgresql:16
  postgresql:
    synchronous:
      method: any          # any (quorum) | first (priority)
      number: 1            # needs instances > number
  storage:
    storageClass: standard
    size: 1Gi
  resources:
    requests:
      cpu: "100m"
      memory: "256Mi"
    limits:
      cpu: "100m"
      memory: "256Mi"
```

Save it as `orders.yaml`, apply it and watch the operator build it:

```bash
kubectl apply -f orders.yaml
kubectl get cluster.postgresql.cnpg.io -n postgresql-demo -w
kubectl get pods -n postgresql-demo
```

The pods come up one after another (`orders-1` first, then the replicas cloned from it). Use the storage class of your cluster in `storageClass`, or remove the line to use the default one.

### Connect

The operator creates a Service per role and a Secret with the application user:

| Service | Goes to |
|---------|---------|
| `orders-rw` | The primary (reads and writes) |
| `orders-ro` | The replicas only |
| `orders-r` | Any instance |

```bash
# The password of the app user, created for the database app
kubectl get secret orders-app -n postgresql-demo -o jsonpath='{.data.password}' | base64 -d

kubectl port-forward svc/orders-rw 5432 -n postgresql-demo
psql "host=localhost port=5432 user=app dbname=app"
```

### Change it while it runs

Edit the manifest or patch the resource, and the operator reconciles:

```bash
# Add a replica: the operator clones a new instance from the primary
kubectl patch cluster.postgresql.cnpg.io orders -n postgresql-demo --type merge -p '{"spec":{"instances":4}}'

# Give every instance more memory: the operator restarts them one by one, replicas first, then the primary
kubectl patch cluster.postgresql.cnpg.io orders -n postgresql-demo --type merge \
  -p '{"spec":{"resources":{"requests":{"memory":"384Mi"},"limits":{"memory":"384Mi"}}}}'
```

> [!NOTE]
>
> Changing `imageName` to a newer PostgreSQL image is also a rolling update. A jump to another major version is a different operation: read the CloudNativePG upgrade notes before you do it on data you care about.

### Databases and roles as manifests

Instead of connecting to run `CREATE DATABASE`, declare it. The `Database` resource asks the operator to create a database on the cluster, owned by a role that exists:

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Database
metadata:
  name: orders-shop
  namespace: postgresql-demo
spec:
  name: shop
  owner: app
  cluster:
    name: orders
```

A `DatabaseRole` creates a login role. Its password comes from a Secret of the `kubernetes.io/basic-auth` type:

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: reporter-password
  namespace: postgresql-demo
type: kubernetes.io/basic-auth
stringData:
  username: reporter
  password: change-me
---
apiVersion: postgresql.cnpg.io/v1
kind: DatabaseRole
metadata:
  name: orders-reporter
  namespace: postgresql-demo
spec:
  name: reporter
  login: true
  cluster:
    name: orders
  passwordSecret:
    name: reporter-password
```

Check what the operator did:

```bash
kubectl get database.postgresql.cnpg.io,databaserole.postgresql.cnpg.io -n postgresql-demo
kubectl exec -n postgresql-demo orders-1 -- psql -U postgres -c '\l'
```

> [!NOTE]
>
> `databaseReclaimPolicy` and `databaseRoleReclaimPolicy` default to `retain`: deleting the `Database` or `DatabaseRole` resource leaves the database or role in PostgreSQL. Set `ensure: absent` to make the operator drop it, or `databaseReclaimPolicy: delete` to drop it when the resource is deleted.

### More resources worth knowing

| Kind | What it gives you |
|------|-------------------|
| `Pooler` | A PgBouncer in front of the cluster, for many short connections |
| `ScheduledBackup` and `Backup` | Backups on a schedule or on demand (they need an object store, see [Object storage]({% link docs/utilities/object-storage.md %})) |
| `ImageCatalog` | A list of PostgreSQL images that clusters pick by major version |

For example, a PgBouncer pooler for the cluster above:

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Pooler
metadata:
  name: orders-pooler
  namespace: postgresql-demo
spec:
  cluster:
    name: orders
  instances: 1
  type: rw
  pgbouncer:
    poolMode: session
```

## OpenSearch with the OpenSearch operator

### Create a cluster

Create the namespace first, then apply an `OpenSearchCluster`. This one runs a single node with the roles `cluster_manager` and `data`, and no Dashboards:

```bash
kubectl create namespace opensearch-demo --dry-run=client -o yaml | kubectl apply -f -
```

```yaml
apiVersion: opensearch.org/v1
kind: OpenSearchCluster
metadata:
  name: logs
  namespace: opensearch-demo
spec:
  security:
    tls:
      transport:
        generate: true     # the operator creates the certificates
      http:
        generate: true
  general:
    serviceName: logs
    version: "3"
  dashboards:
    enable: false          # set to true to add OpenSearch Dashboards
  nodePools:
    - component: nodes
      replicas: 1
      diskSize: "1Gi"
      persistence:
        pvc:
          storageClass: standard
          accessModes:
            - ReadWriteOnce
      resources:
        requests:
          cpu: "250m"
          memory: "1Gi"
        limits:
          cpu: "250m"
          memory: "1Gi"
      roles:
        - "cluster_manager"
        - "data"
```

```bash
kubectl apply -f logs.yaml
kubectl get opensearchcluster.opensearch.org -n opensearch-demo -w
kubectl get pods -n opensearch-demo
```

The first start takes a few minutes: the operator creates the certificates and the security configuration, and only then starts the node.

### Connect

The operator generates a random password for the `admin` user. There is no default `admin` / `admin`:

```bash
kubectl get secret logs-admin-password -n opensearch-demo -o jsonpath='{.data.password}' | base64 -d

kubectl port-forward svc/logs 9200 -n opensearch-demo
curl -k -u "admin:$(kubectl get secret logs-admin-password -n opensearch-demo -o jsonpath='{.data.password}' | base64 -d)" \
  "https://localhost:9200/_cluster/health?pretty"
```

`-k` skips the check of the self-signed certificate that the operator generated.

### Change it while it runs

```bash
# Grow the pool to three nodes (about 3Gi of memory in total with this sizing)
kubectl patch opensearchcluster.opensearch.org logs -n opensearch-demo --type json \
  -p '[{"op":"replace","path":"/spec/nodePools/0/replicas","value":3}]'
```

The operator adds the new nodes and moves data onto them. To upgrade, change `general.version` (and `dashboards.version`) to a newer release than the one that runs. The operator then restarts the nodes one at a time. Keep `"3"` to follow the latest 3.x image, or pin a full version such as `"3.0.0"` for a repeatable setup.

### Users, roles and bindings as manifests

The security objects are resources too. Create a user whose password is in a Secret, a role that can read and write only `shop-*` indices, and a binding that connects them:

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: shop-user-password
  namespace: opensearch-demo
stringData:
  password: change-me
---
apiVersion: opensearch.org/v1
kind: OpensearchUser
metadata:
  name: shop
  namespace: opensearch-demo
spec:
  opensearchCluster:
    name: logs
  passwordFrom:
    name: shop-user-password
    key: password
---
apiVersion: opensearch.org/v1
kind: OpensearchRole
metadata:
  name: shop-writer
  namespace: opensearch-demo
spec:
  opensearchCluster:
    name: logs
  clusterPermissions:
    - cluster_composite_ops_ro
  indexPermissions:
    - indexPatterns:
        - "shop-*"
      allowedActions:
        - read
        - write
        - create_index
---
apiVersion: opensearch.org/v1
kind: OpensearchUserRoleBinding
metadata:
  name: shop-writer-binding
  namespace: opensearch-demo
spec:
  opensearchCluster:
    name: logs
  roles:
    - shop-writer
  users:
    - shop
```

Give the operator about a minute (it checks every 30 seconds), then test the boundary. The user writes to `shop-orders` but is refused elsewhere:

```bash
curl -k -u shop:change-me -X PUT "https://localhost:9200/shop-orders/_doc/1" \
  -H "Content-Type: application/json" -d '{"item":"book"}'     # 201 created
curl -k -u shop:change-me -X PUT "https://localhost:9200/other/_doc/1" \
  -H "Content-Type: application/json" -d '{"item":"book"}'     # 403 forbidden
```

### More resources worth knowing

| Kind | What it manages |
|------|-----------------|
| `OpensearchIndexTemplate` and `OpensearchComponentTemplate` | Index templates and their building blocks |
| `OpenSearchISMPolicy` | Index lifecycle: roll over, move and delete old indices |
| `OpensearchSnapshotPolicy` | Scheduled snapshots |
| `OpensearchTenant` and `OpensearchActionGroup` | Dashboards tenants and named sets of permissions |

## Clean up

Deleting a cluster resource makes the operator remove what it created. Check for leftover volumes afterwards, because a PVC can outlive its cluster depending on the storage class and the operator:

```bash
kubectl delete -f orders.yaml
kubectl delete -f logs.yaml
kubectl get pvc -n postgresql-demo
kubectl get pvc -n opensearch-demo
```

The demo clusters that the playbook applies live in their own namespaces. Delete the namespace to remove the demo with everything in it, for example `kubectl delete namespace postgresql-demo`.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| The OpenSearch operator install fails or its webhook has no certificate | cert-manager is not installed | Run `./scripts/setup.sh <distribution> utils certmanager`, then the `operator` tag again |
| Pods stay `Pending` | The PVCs wait for a StorageClass that does not exist | Set a class that exists in `storageClass`, or remove the line to use the default one |
| A `Database` or `DatabaseRole` does nothing | The cluster is not ready yet, or the owner role does not exist | `kubectl describe` the resource and read its status, wait for the cluster to be healthy |
| A deleted `Database` is still in PostgreSQL | The reclaim policy is `retain` | Set `ensure: absent` or `databaseReclaimPolicy: delete` |
| OpenSearch nodes restart in a loop on `vm.max_map_count` | The kernel setting is too low and the init container cannot raise it | Set `vm.max_map_count=262144` on the nodes |
| `401` or `403` from OpenSearch | Wrong password, or the role does not match the index pattern | Read the password from the `<name>-admin-password` Secret, check the role and binding |

## Learn more

- Next, use the PostgreSQL cluster for more than tables, with runnable files: [PostgreSQL beyond tables]({% link examples/postgresql-beyond-tables/README.md %})
- Back it up to the object store and restore it to a point in time: [PostgreSQL backup and restore]({% link examples/postgresql-backup-restore/README.md %})
- Scale workers from a PostgreSQL job queue with KEDA: [Autoscaling with HPA and KEDA]({% link examples/keda-autoscaling/README.md %})
- [CloudNativePG documentation](https://cloudnative-pg.io/documentation/current/)
- [OpenSearch Kubernetes operator user guide](https://github.com/opensearch-project/opensearch-k8s-operator/blob/main/docs/userguide/main.md)
- [Kubernetes operator pattern](https://kubernetes.io/docs/concepts/extend-kubernetes/operator/)
