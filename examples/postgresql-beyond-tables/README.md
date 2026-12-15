
# PostgreSQL beyond tables

One PostgreSQL cluster can store your data, search it by meaning, carry your background jobs, hold documents and act as a small cache. This page shows how, and what the CloudNativePG operator does for each part.

**Table of Content**
- [PostgreSQL beyond tables](#postgresql-beyond-tables)
  - [What is in this folder](#what-is-in-this-folder)
  - [Before you start](#before-you-start)
  - [Why bother](#why-bother)
  - [Do you need the operator?](#do-you-need-the-operator)
  - [Get an extension into the cluster](#get-an-extension-into-the-cluster)
    - [1. It is already in the image: declare it](#1-it-is-already-in-the-image-declare-it)
    - [2. It is plain SQL: run it when the cluster is created](#2-it-is-plain-sql-run-it-when-the-cluster-is-created)
    - [3. It needs files on the server: use an extension image](#3-it-needs-files-on-the-server-use-an-extension-image)
  - [Vector search with pgvector](#vector-search-with-pgvector)
    - [Search and filter in one query](#search-and-filter-in-one-query)
    - [Indexes](#indexes)
    - [Smaller vectors](#smaller-vectors)
  - [Queues with pgmq](#queues-with-pgmq)
    - [Install it when the cluster is created](#install-it-when-the-cluster-is-created)
    - [The life of a message](#the-life-of-a-message)
  - [Queues with plain SQL](#queues-with-plain-sql)
    - [`FOR UPDATE SKIP LOCKED`: many workers, no duplicates](#for-update-skip-locked-many-workers-no-duplicates)
    - [`LISTEN` / `NOTIFY`: wake a worker up](#listen--notify-wake-a-worker-up)
  - [Documents with jsonb](#documents-with-jsonb)
    - [Read documents](#read-documents)
    - [Change one field](#change-one-field)
    - [Index and protect](#index-and-protect)
  - [DocumentDB: the MongoDB API on PostgreSQL](#documentdb-the-mongodb-api-on-postgresql)
    - [And on Kubernetes?](#and-on-kubernetes)
    - [jsonb or DocumentDB?](#jsonb-or-documentdb)
  - [Key-value with hstore](#key-value-with-hstore)
  - [Cache with unlogged tables](#cache-with-unlogged-tables)
  - [Search](#search)
  - [What changes when the operator runs it](#what-changes-when-the-operator-runs-it)
  - [Choose](#choose)
  - [Troubleshooting](#troubleshooting)
  - [Learn more](#learn-more)


## What is in this folder

Run the commands from this folder. The README explains each step, and the files hold the parts you apply or run:

| File | What it is | Section |
|------|------------|---------|
| `manifests/database-vectors.yaml` | A `Database` with pgvector, `pg_trgm` and `hstore` | [Get an extension](#get-an-extension-into-the-cluster) |
| `manifests/cluster-queue.yaml` | A small cluster that installs pgmq when it is created | [Queues with pgmq](#queues-with-pgmq) |
| `sql/grants.sql` | Lets the application role use the pgmq schema | [Queues with pgmq](#queues-with-pgmq) |
| `sql/01-pgvector.sql` | Vector search | [pgvector](#vector-search-with-pgvector) |
| `sql/02-pgmq-lifecycle.sql` | The life of a pgmq message | [pgmq](#queues-with-pgmq) |
| `sql/03-skip-locked-notify.sql` | A job table with `SKIP LOCKED` and `NOTIFY` | [Plain SQL queues](#queues-with-plain-sql) |
| `sql/04-jsonb-documents.sql` | Documents with `jsonb` | [jsonb](#documents-with-jsonb) |
| `sql/05-keyvalue-cache-search.sql` | `hstore`, an unlogged cache and search | [Key-value](#key-value-with-hstore) |
| `documentdb-quickstart.py` | The MongoDB API on PostgreSQL (DocumentDB) | [DocumentDB](#documentdb-the-mongodb-api-on-postgresql) |

Run a file in a database with, for example:

```bash
kubectl exec -i -n postgresql-demo cluster-demo-1 -- psql -d app < sql/04-jsonb-documents.sql
```

## Before you start

You need the CloudNativePG operator and its demo cluster. Set these in `ansible/inventories/host_vars/master.yaml`:

```yaml
utilities:
  operator:
    enable: true
    postgresql:
      enable: true
      demo:
        enable: true       # cluster-demo in namespace postgresql-demo
```

Then install it on your cluster (`<distribution>` is `kind`, `k3s` or `rke2`):

```bash
./scripts/setup.sh <distribution> utils operator
kubectl get cluster.postgresql.cnpg.io -n postgresql-demo
```

The [Operators](../../docs/utilities/operator.md) page explains the operator and the demo cluster in detail. The `queue` cluster below does not need the demo, only the operator.

## Why bother

Kubewekend already gives you PostgreSQL through an operator (see [Operators](../../docs/utilities/operator.md)). Before you add Kafka, NATS, MongoDB, Redis or a vector database to a small project, check what PostgreSQL does by itself. For a lab or a small product the answer is often "enough", and you have one thing to back up, secure and learn.

Every example on this page was run on `ghcr.io/cloudnative-pg/postgresql:16` (PostgreSQL 16.15), the image the demo cluster uses, unless it says otherwise. Here is what that image contains:

| You want | Use | In the stock image |
|----------|-----|--------------------|
| Vector search (AI embeddings) | `pgvector` | Yes (0.8.6) |
| A message queue | `pgmq`, or a table with `SKIP LOCKED` | `pgmq` no (SQL-only install, below), `SKIP LOCKED` is built in |
| Documents (MongoDB-like) | `jsonb`, [DocumentDB](#documentdb-the-mongodb-api-on-postgresql) | `jsonb` is built in, DocumentDB needs its own image |
| Key-value | `hstore` | Yes |
| A cache | Unlogged tables | Built in |
| Search | Full text search, `pg_trgm`, `unaccent` | Yes |
| Scheduled jobs | `pg_cron` | No |
| Maps, time series | PostGIS, TimescaleDB | No |

You can list what your own image has, because the list changes with the image:

```bash
kubectl exec -n postgresql-demo cluster-demo-1 -- \
  psql -c "SELECT name, default_version FROM pg_available_extensions ORDER BY name"
```

## Do you need the operator?

All the SQL on this page runs on any PostgreSQL 16. The operator does not change what a vector, a queue or a document is. It changes how you **install, declare and keep alive** the database that holds them:

| Task | With CloudNativePG | Without it |
|------|--------------------|------------|
| Enable an extension | Declare it in a `Database` resource, it comes back if you rebuild the cluster | `CREATE EXTENSION` by hand in each database |
| Install SQL such as pgmq | `postInitApplicationSQLRefs` runs it once at creation | `psql -f` yourself |
| Add a server-side extension (`pg_cron`, PostGIS) | An extension image or your own image | Install the package on the server |
| Replicas and failover | `instances: 3`, the operator promotes a replica | You build and watch it |
| A stable address for the primary and the replicas | Services `-rw`, `-ro`, `-r` | Your own proxy or DNS |
| Many short connections | A `Pooler` (PgBouncer) | Your own PgBouncer |

The rest of the page uses the demo cluster from the Operators page (`cluster-demo` in namespace `postgresql-demo`). Where the operator changes something, it is called out in [What changes when the operator runs it](#what-changes-when-the-operator-runs-it).

## Get an extension into the cluster

An extension has two steps: the files must be on the server, and then `CREATE EXTENSION` must run in **each database** that uses it.

### 1. It is already in the image: declare it

For pgvector, `pg_trgm`, `hstore` and the other contrib extensions, the operator creates them for you. Add them to a `Database` resource:

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Database
metadata:
  name: app-vectors
  namespace: postgresql-demo
spec:
  name: vectors
  owner: app
  cluster:
    name: cluster-demo
  extensions:
    - name: vector
    - name: pg_trgm
    - name: hstore
```

```bash
kubectl apply -f manifests/database-vectors.yaml
kubectl get database.postgresql.cnpg.io -n postgresql-demo
kubectl exec -n postgresql-demo cluster-demo-1 -- psql -d vectors -c "\dx"
```

Each extension also accepts `ensure` (`present` by default, or `absent` to remove it) and `version`. Without a version you get the one in the control file of the image.

Without the operator, the same step is `CREATE EXTENSION vector;` in the database.

### 2. It is plain SQL: run it when the cluster is created

Some projects, such as pgmq, can install as an ordinary SQL file into a schema, with no files on the server. CloudNativePG can run SQL files from a ConfigMap right after it creates the cluster. The [pgmq section](#queues-with-pgmq) uses this.

### 3. It needs files on the server: use an extension image

Extensions such as `pg_cron`, PostGIS or the DocumentDB engine need libraries on the PostgreSQL server, so `CREATE EXTENSION` alone cannot work:

```text
ERROR:  extension "pg_cron" is not available
DETAIL:  Could not open extension control file ".../pg_cron.control": No such file or directory.
```

You have two options. The first is your own PostgreSQL image, set in `spec.imageName`. The second is an extension image: the Cluster resource has `spec.postgresql.extensions`, which mounts the extension from a separate OCI image into the PostgreSQL pod:

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: with-extension-image
  namespace: postgresql-demo
spec:
  instances: 1
  imageName: ghcr.io/cloudnative-pg/postgresql:16
  storage:
    size: 1Gi
  postgresql:
    shared_preload_libraries:
      - pg_stat_statements
    parameters:
      pg_stat_statements.track: all
    extensions:
      - name: my-extension
        image:
          reference: registry.example.com/my-extension:1.0.0
          pullPolicy: IfNotPresent
```

> [!NOTE]
>
> The manifest above is checked against the CloudNativePG CRD of chart 0.30.0, but `registry.example.com/my-extension` is a placeholder: no extension image was run for this page. Read the [CloudNativePG extensions documentation](https://cloudnative-pg.io/documentation/current/imagevolume_extensions/) for the Kubernetes version and feature gate it needs, and for the image layout it expects.

Extensions that run inside the server process (`pg_cron`, `pg_stat_statements`) also need `shared_preload_libraries`, which restarts PostgreSQL. A plain `CREATE EXTENSION` is enough for the others.

## Vector search with pgvector

A vector is a list of numbers that a model produces for a piece of text, an image or anything else. Things with similar meaning get vectors that are close together. pgvector stores them in a `vector(n)` column and finds the nearest ones.

This example uses 3 numbers so you can read it. A real model gives 384, 768, 1536 or more, and the SQL stays the same.

```bash
kubectl exec -it -n postgresql-demo cluster-demo-1 -- psql -d vectors
```

```sql
CREATE TABLE docs (
  id        bigserial PRIMARY KEY,
  title     text NOT NULL,
  topic     text NOT NULL,
  embedding vector(3) NOT NULL
);

INSERT INTO docs (title, topic, embedding) VALUES
  ('How to scale a Deployment',    'kubernetes', '[0.90, 0.10, 0.00]'),
  ('Rolling updates explained',    'kubernetes', '[0.85, 0.20, 0.05]'),
  ('Tuning PostgreSQL autovacuum', 'database',   '[0.05, 0.90, 0.10]'),
  ('Indexes and query plans',      'database',   '[0.10, 0.85, 0.15]'),
  ('Baking sourdough bread',       'cooking',    '[0.00, 0.10, 0.95]');
```

Find the three nearest documents to a "kubernetes-like" question. `<=>` is cosine distance, so smaller means closer:

```sql
SELECT title, round((embedding <=> '[0.88, 0.15, 0.02]')::numeric, 4) AS cosine_distance
FROM docs ORDER BY embedding <=> '[0.88, 0.15, 0.02]' LIMIT 3;
```

```text
           title           | cosine_distance
---------------------------+-----------------
 How to scale a Deployment |          0.0019
 Rolling updates explained |          0.0025
 Indexes and query plans   |          0.7184
```

The two Kubernetes documents are first, and the cooking page never shows up in the top three. This is the answer to "what is similar", with no keyword in common.

| Operator | Distance | Use when |
|----------|----------|----------|
| `<=>` | Cosine | The default for text embeddings |
| `<->` | Euclidean (L2) | Your model asks for it |
| `<#>` | Negative inner product | Vectors are normalized and you want speed |

### Search and filter in one query

This is the main reason to keep vectors next to your data. A dedicated vector database needs a second query, a join in your app, or a copy of the filter fields. Here it is one `WHERE`:

```sql
SELECT title FROM docs WHERE topic = 'database'
ORDER BY embedding <=> '[0.88, 0.15, 0.02]' LIMIT 1;
```

```text
          title
-------------------------
 Indexes and query plans
```

### Indexes

Without an index PostgreSQL compares the query with every row, which is exact and fine up to a few thousand rows. For more, add an approximate index:

```sql
-- HNSW: better recall and speed, slower to build, no training step
CREATE INDEX docs_embedding_hnsw ON docs
  USING hnsw (embedding vector_cosine_ops) WITH (m = 16, ef_construction = 64);

-- IVFFlat: smaller and faster to build, but needs data in the table first
CREATE INDEX docs_embedding_ivf ON docs
  USING ivfflat (embedding vector_cosine_ops) WITH (lists = 100);
```

Check that the planner uses it. On a tiny table it prefers a scan, so force the index to see the plan:

```sql
SET enable_seqscan = off;
EXPLAIN (COSTS OFF) SELECT title FROM docs ORDER BY embedding <=> '[0.88, 0.15, 0.02]' LIMIT 3;
```

```text
 Limit
   ->  Index Scan using docs_embedding_hnsw on docs
         Order By: (embedding <=> '[0.88,0.15,0.02]'::vector)
```

Two settings matter for approximate indexes:

- `SET hnsw.ef_search = 100;` raises recall at the cost of speed (the default is 40).
- `SET hnsw.iterative_scan = relaxed_order;` helps when a `WHERE` removes many of the rows the index returns: the index keeps scanning until it has enough rows, so a filtered query does not return fewer rows than `LIMIT`.

### Smaller vectors

pgvector can store `halfvec` (half precision, half the space) and binary-quantize a vector into bits:

```sql
SELECT '[1,2,3]'::vector(3)::halfvec(3) AS half, binary_quantize('[1,-2,3]'::vector)::text AS bits;
```

```text
  half   | bits
---------+------
 [1,2,3] | 101
```

The dimension is checked when you insert, so a wrong model or a wrong size is caught at once:

```text
ERROR:  expected 3 dimensions, not 2
```

## Queues with pgmq

pgmq is a message queue written in SQL, with the shape of Amazon SQS: you `send` a message, a worker `read`s it and it becomes invisible for a while (the **visibility timeout**), and the worker `delete`s or `archive`s it when the work is done. If the worker crashes, the timeout runs out and the message comes back.

The stock image does not contain the pgmq extension (`CREATE EXTENSION pgmq` fails with the error shown above). pgmq also ships as a SQL file that creates a `pgmq` schema in any PostgreSQL. This page uses that file, pinned to the `v1.10.0` tag.

> [!NOTE]
>
> The SQL file was read before it was run: it only creates objects in the `pgmq` schema, and it does not touch files, roles or the network. Read it yourself the same way before you run any SQL from the internet on your database.

### Install it when the cluster is created

Download the file, and look at the grants. The cluster runs the SQL as a superuser, so the objects belong to `postgres`, and your application user needs permission to use them. Without it you get `ERROR: permission denied for schema pgmq`.

```bash
curl -fsSL -o pgmq.sql https://raw.githubusercontent.com/pgmq/pgmq/v1.10.0/pgmq-extension/sql/pgmq.sql
```

```sql
-- sql/grants.sql
GRANT USAGE, CREATE ON SCHEMA pgmq TO app;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA pgmq TO app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA pgmq TO app;
ALTER DEFAULT PRIVILEGES IN SCHEMA pgmq GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app;
ALTER DEFAULT PRIVILEGES IN SCHEMA pgmq GRANT USAGE, SELECT ON SEQUENCES TO app;
```

Put both files in a ConfigMap. The key of each file is its file name:

```bash
kubectl create namespace postgresql-demo --dry-run=client -o yaml | kubectl apply -f -
kubectl create configmap pgmq-sql -n postgresql-demo --from-file=pgmq.sql --from-file=sql/grants.sql
```

The file is 46 KB, far below the 1 MiB limit of a ConfigMap. Now create a small cluster that runs both files, in this order, in its application database:

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: queue
  namespace: postgresql-demo
spec:
  instances: 1
  imageName: ghcr.io/cloudnative-pg/postgresql:16
  storage:
    size: 1Gi
  resources:
    requests:
      cpu: "100m"
      memory: "256Mi"
    limits:
      cpu: "100m"
      memory: "256Mi"
  bootstrap:
    initdb:
      database: queue
      owner: app
      postInitApplicationSQLRefs:
        configMapRefs:
          - name: pgmq-sql
            key: pgmq.sql
          - name: pgmq-sql
            key: grants.sql
```

```bash
kubectl apply -f manifests/cluster-queue.yaml
kubectl get cluster.postgresql.cnpg.io -n postgresql-demo
```

> [!NOTE]
>
> `postInitApplicationSQLRefs` runs once, when the cluster is first created. For a cluster that already runs, execute the same two files yourself: `kubectl exec -i -n postgresql-demo cluster-demo-1 -- psql -d app < pgmq.sql` (then `grants.sql`).

The same two files were run in this order by a superuser in a database owned by a non-superuser `app`, and then the queue worked when connected as `app`. The cluster resource itself was only validated against the CRD, not started.

### The life of a message

Connect to the `queue` database and walk through it:

```bash
kubectl exec -it -n postgresql-demo queue-1 -- psql -d queue
```

```sql
SELECT pgmq.create('orders');

SELECT * FROM pgmq.send('orders', '{"order_id": 1, "item": "book"}');
SELECT * FROM pgmq.send_batch('orders', ARRAY['{"order_id": 2}', '{"order_id": 3}']::jsonb[]);
```

A worker reads one message and hides it for 30 seconds. `read_ct` counts how often it was read:

```sql
SELECT msg_id, read_ct, message FROM pgmq.read('orders', 30, 1);
```

```text
 msg_id | read_ct |             message
--------+---------+---------------------------------
      1 |       1 | {"item": "book", "order_id": 1}
```

A second worker that reads right now does not get the same message. It gets the next one:

```sql
SELECT msg_id, read_ct, message FROM pgmq.read('orders', 30, 1);
```

```text
 msg_id | read_ct |     message
--------+---------+-----------------
      2 |       1 | {"order_id": 2}
```

When a worker is done it deletes the message, or archives it to keep a history:

```sql
SELECT pgmq.delete('orders', 1);
SELECT pgmq.archive('orders', 2);

SELECT queue_length, total_messages FROM pgmq.metrics('orders');
SELECT msg_id, message FROM pgmq.a_orders;    -- the archive table
```

```text
 queue_length | total_messages
--------------+----------------
            1 |              3
```

A worker that crashes never deletes its message. When the timeout ends, the message is visible again and its `read_ct` goes up. To see it without waiting, make a message visible by hand:

```sql
SELECT pgmq.set_vt('orders', 3, 0);
SELECT msg_id, read_ct FROM pgmq.read('orders', 30, 1);    -- message 3 is back
```

Other calls you will use:

| Call | What it does |
|------|--------------|
| `pgmq.send('q', msg, 60)` | Delivers the message after a delay of 60 seconds |
| `pgmq.pop('q')` | Reads and deletes in one step (the message is lost if the worker crashes after) |
| `pgmq.read_with_poll(...)` | Waits for a message instead of returning nothing |
| `pgmq.create_unlogged('q')` | A faster queue that is emptied after a crash |
| `pgmq.metrics('q')` | Length, age of the oldest message, total |
| `pgmq.drop_queue('q')` | Removes the queue and its archive |

Each queue is two ordinary tables, `pgmq.q_<name>` and `pgmq.a_<name>`. You can query them, join them with your own tables, and back them up with the rest of the database.

> [!NOTE]
>
> pgmq delivers **at least once**: after a crash or a timeout the same message can be handled twice. Make the worker idempotent, for example by using the order id as a key before it charges a card.

Partitioned queues (`pgmq.create_partitioned`) need the `pg_partman` extension, which is not in the stock image either, so this page does not use them.

## Queues with plain SQL

If you only need a job table, you do not need pgmq. Two PostgreSQL features are enough.

### `FOR UPDATE SKIP LOCKED`: many workers, no duplicates

```sql
CREATE TABLE jobs (
  id        bigserial PRIMARY KEY,
  payload   jsonb NOT NULL,
  status    text NOT NULL DEFAULT 'queued',
  locked_at timestamptz
);
CREATE INDEX jobs_queued_idx ON jobs (id) WHERE status = 'queued';
```

A worker claims one job. Rows that another worker has locked are skipped instead of waited for:

```sql
WITH next AS (
  SELECT id FROM jobs WHERE status = 'queued'
  ORDER BY id FOR UPDATE SKIP LOCKED LIMIT 1
)
UPDATE jobs SET status = 'running', locked_at = now()
FROM next WHERE jobs.id = next.id
RETURNING jobs.id, jobs.payload;
```

With two workers claiming at the same moment (one held its transaction open for 3 seconds), worker A got job 1 and worker B got job 2. No job went to both.

A worker that dies leaves its job in `running`. Put the stuck jobs back after a time limit, from a CronJob or any scheduler:

```sql
UPDATE jobs SET status = 'queued', locked_at = NULL
WHERE status = 'running' AND locked_at < now() - interval '5 minutes'
RETURNING id;
```

The partial index covers only queued rows, so it stays small however many finished jobs the table keeps.

### `LISTEN` / `NOTIFY`: wake a worker up

Polling every second works, but PostgreSQL can tell a worker when a job arrives:

```sql
CREATE FUNCTION notify_job() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_notify('new_job', NEW.id::text);
  RETURN NEW;
END $$;

CREATE TRIGGER jobs_notify AFTER INSERT ON jobs
FOR EACH ROW EXECUTE FUNCTION notify_job();
```

A session that ran `LISTEN new_job` receives this when another session inserts a row:

```text
Asynchronous notification "new_job" with payload "5" received from server process with PID 306.
```

A notification is a hint, not a queue: a listener that is not connected misses it. The worker should still check the table when it starts. Keep a direct or session-mode connection for `LISTEN`: a pooler in transaction mode does not keep it.

A queue inside PostgreSQL has one real advantage: you can enqueue a job in the **same transaction** as the data change, so a job never exists without its data, and the data never exists without its job. Kafka and NATS cannot give you that.

## Documents with jsonb

A `jsonb` column stores a JSON document in a binary form that PostgreSQL can index and query. You keep one table for the documents, and the rest of your data stays relational. Run the SQL in the `app` database:

```bash
kubectl exec -it -n postgresql-demo cluster-demo-1 -- psql -d app
```

```sql
CREATE TABLE orders (
  id  bigserial PRIMARY KEY,
  doc jsonb NOT NULL
);

INSERT INTO orders (doc) VALUES
  ('{"customer":"ann","status":"new","total":30,"items":[{"sku":"book","qty":2}],"tags":["gift","uk"]}'),
  ('{"customer":"bob","status":"paid","total":12,"items":[{"sku":"pen","qty":10}],"tags":["bulk"]}'),
  ('{"customer":"ann","status":"paid","total":20,"items":[{"sku":"pen","qty":1},{"sku":"book","qty":1}],"tags":["uk"]}');
```

### Read documents

`->` returns `jsonb`, `->>` returns text. Cast when you need a number:

```sql
SELECT doc->>'customer' AS customer, (doc->>'total')::int AS total FROM orders ORDER BY id;
```

The query operators:

| You want | SQL | MongoDB equivalent |
|----------|-----|--------------------|
| A document that contains these fields | `doc @> '{"status":"paid","customer":"ann"}'` | `find({status: "paid", customer: "ann"})` |
| An array that has a value | `doc->'tags' ? 'uk'` | `find({tags: "uk"})` |
| An array element with several conditions | `doc @? '$.items[*] ? (@.sku == "book" && @.qty >= 2)'` | `$elemMatch` |
| Group and sum | `GROUP BY doc->>'customer'` | `aggregate([{$group: ...}])` |

Turn an array into rows with `jsonb_array_elements`:

```sql
SELECT o.id, i->>'sku' AS sku, (i->>'qty')::int AS qty
FROM orders o, jsonb_array_elements(o.doc->'items') i ORDER BY 1, 2;
```

```text
 id | sku  | qty
----+------+-----
  1 | book |   2
  2 | pen  |  10
  3 | book |   1
  3 | pen  |   1
```

### Change one field

Replace or add fields without rewriting the whole document in your code:

```sql
UPDATE orders
SET doc = jsonb_set(doc, '{status}', '"shipped"') || '{"shipped_by":"dhl"}'
WHERE doc->>'customer' = 'bob'
RETURNING doc;
```

### Index and protect

```sql
-- the whole document: supports @>, ?, @? and @@
CREATE INDEX orders_doc_gin ON orders USING gin (doc);

-- smaller and faster, but it does not support the ? operator
CREATE INDEX orders_doc_path ON orders USING gin (doc jsonb_path_ops);

-- one field you filter or sort on a lot
CREATE INDEX orders_customer ON orders ((doc->>'customer'));
```

A document store has no schema, and in PostgreSQL you can choose how much of one you want. A generated column gives SQL a normal column for a field, and a check constraint stops bad documents:

```sql
ALTER TABLE orders ADD COLUMN customer text GENERATED ALWAYS AS (doc->>'customer') STORED;

ALTER TABLE orders ADD CONSTRAINT doc_has_customer
  CHECK (doc ? 'customer' AND jsonb_typeof(doc->'items') = 'array');
```

```text
ERROR:  new row for relation "orders" violates check constraint "doc_has_customer"
DETAIL:  Failing row contains (4, {"status": "x"}, null).
```

## DocumentDB: the MongoDB API on PostgreSQL

`jsonb` gives you documents, but your application still speaks SQL. [DocumentDB](https://github.com/documentdb/documentdb) is an open source (MIT) project that adds a MongoDB-compatible layer on top of PostgreSQL, so existing MongoDB drivers and queries work. It has three parts:

| Part | What it does |
|------|--------------|
| `pg_documentdb_core` | A PostgreSQL extension that adds the BSON data type |
| `pg_documentdb` | The CRUD, query and index operations on documents |
| `pg_documentdb_gw` | A gateway that speaks the MongoDB wire protocol and turns requests into SQL |

[FerretDB](https://github.com/FerretDB/FerretDB) is a separate project that can use DocumentDB as its backend.

The stock PostgreSQL image does not have these extensions, so DocumentDB runs from its own image. The project publishes a local image for development, which bundles PostgreSQL and the gateway. This was tested with Docker on a laptop, not on Kubernetes:

```bash
docker run -d --name documentdb -p 127.0.0.1:10260:10260 \
  -e DOCUMENTDB_USAGE_TELEMETRY=false \
  ghcr.io/documentdb/documentdb/documentdb-local:latest \
  --username lab --password lab-password
```

> [!NOTE]
>
> The image sends anonymous usage telemetry unless you set `DOCUMENTDB_USAGE_TELEMETRY=false`, as above. The port is published on `127.0.0.1` only, so the lab database is not open to your network. `latest` moves: pin a version tag once you have one you like.

Use any MongoDB driver. This one is Python (`pip install pymongo`). The certificate is self-signed, so the lab turns the check off:

```python
import pymongo

client = pymongo.MongoClient(
    "mongodb://lab:lab-password@127.0.0.1:10260/?tls=true&tlsAllowInvalidCertificates=true"
)
print(client.server_info()["version"])            # 7.0.0

orders = client["shop"].create_collection("orders")
orders.insert_many([
    {"customer": "ann", "items": [{"sku": "book", "qty": 2}], "total": 30, "status": "new"},
    {"customer": "bob", "items": [{"sku": "pen", "qty": 10}], "total": 12, "status": "paid"},
    {"customer": "ann", "items": [{"sku": "pen", "qty": 1}, {"sku": "book", "qty": 1}], "total": 20, "status": "paid"},
])

print(orders.count_documents({"status": "paid"}))                     # 2
print([d["customer"] for d in orders.find(
    {"items": {"$elemMatch": {"sku": "book", "qty": {"$gte": 2}}}})])  # ['ann']
orders.update_one({"customer": "bob"}, {"$set": {"status": "shipped"}, "$inc": {"total": 1}})
print(list(orders.aggregate([{"$group": {"_id": "$customer", "sum": {"$sum": "$total"}}}])))
orders.create_index([("customer", pymongo.ASCENDING)])
```

Inserts, filters on arrays (`$elemMatch`), updates with `$set` and `$inc`, an aggregation pipeline and an index all worked, and the server answered as MongoDB 7.0. The image used here was built on 12 November 2026, the date of release v1.2 (v1.0 came out in October 2026).

Stop it and remove it when you are done:

```bash
docker rm -f documentdb
```

### And on Kubernetes?

The DocumentDB project has a Kubernetes operator, announced in November 2025 in the [Microsoft Open Source blog](https://opensource.microsoft.com/blog/2025/11/05/documentdb-goes-cloud-native-introducing-the-documentdb-kubernetes-operator/). It builds on CloudNativePG, the same operator as the demo cluster. That is what to read next, but it was **not** tested for this page. Kubewekend does not install it for you yet.

### jsonb or DocumentDB?

| | `jsonb` | DocumentDB |
|---|---------|------------|
| Application talks | SQL | MongoDB driver and queries |
| Mix documents and relational tables | Same query, same transaction | Separate world, own gateway |
| Setup in Kubewekend | Nothing, it is in the image | Its own image or operator |
| Best when | New code, you like SQL | Existing MongoDB code you want to keep |

## Key-value with hstore

`hstore` is a column type for flat string key-value pairs. It is a good fit for per-user settings and feature flags:

```sql
CREATE EXTENSION hstore;

CREATE TABLE settings (owner text PRIMARY KEY, kv hstore NOT NULL DEFAULT ''::hstore);
INSERT INTO settings VALUES ('ann', 'theme=>dark, lang=>en'), ('bob', 'theme=>light');

SELECT owner, kv->'theme' AS theme, kv ? 'lang' AS has_lang FROM settings ORDER BY 1;
```

```text
 owner | theme | has_lang
-------+-------+----------
 ann   | dark  | t
 bob   | light | f
```

Add, change and delete a key:

```sql
UPDATE settings SET kv = kv || 'lang=>vi'::hstore WHERE owner = 'bob';
UPDATE settings SET kv = delete(kv, 'lang') WHERE owner = 'ann';
```

If a value can be a number, a list or a nested object, use `jsonb` instead: `hstore` only has strings.

## Cache with unlogged tables

An **unlogged** table skips the write-ahead log, so writes are faster, and in exchange it is emptied if PostgreSQL crashes. That is the behaviour of a cache.

```sql
CREATE UNLOGGED TABLE cache (
  key        text PRIMARY KEY,
  value      jsonb NOT NULL,
  expires_at timestamptz NOT NULL
);
CREATE INDEX cache_expires_idx ON cache (expires_at);
```

```sql
-- SET with a time to live: an upsert
INSERT INTO cache (key, value, expires_at)
VALUES ('user:1', '{"name":"ann"}', now() + interval '60 seconds')
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, expires_at = EXCLUDED.expires_at;

-- GET: an expired row can still be stored, so always filter on the time
SELECT value FROM cache WHERE key = 'user:1' AND expires_at > now();

-- sweep: run it from a CronJob (pg_cron is not in the image)
DELETE FROM cache WHERE expires_at <= now();
```

A counter works the same way, and the increment is atomic:

```sql
CREATE UNLOGGED TABLE counters (key text PRIMARY KEY, n bigint NOT NULL DEFAULT 0);
INSERT INTO counters VALUES ('hits', 1)
ON CONFLICT (key) DO UPDATE SET n = counters.n + 1 RETURNING n;      -- 1, then 2, then 3
```

The crash behaviour was tested. A logged table and an unlogged table each got 100 rows and a checkpoint, then the server was stopped without a clean shutdown and started again:

```text
before crash: logged=100 unlogged=100
after crash:  logged=100 unlogged=0
```

> [!NOTE]
>
> PostgreSQL does not replicate unlogged tables to the standby servers. With `instances: 3` in CloudNativePG, the replicas have an empty cache table, and after a failover the new primary starts with an empty cache. For a cache that is fine. For anything you cannot rebuild, use a normal table.

Two more tools that behave like a cache:

```sql
CREATE TABLE sales (day date, amount int);
INSERT INTO sales
  SELECT d::date, (random() * 100)::int FROM generate_series('2026-12-01'::date, '2026-12-10', '1 day') d;

-- a slow query kept as a table, refreshed on demand without blocking readers
CREATE MATERIALIZED VIEW sales_per_week AS
  SELECT date_trunc('week', day) AS week, sum(amount) AS total FROM sales GROUP BY 1;
CREATE UNIQUE INDEX ON sales_per_week (week);       -- required for CONCURRENTLY
REFRESH MATERIALIZED VIEW CONCURRENTLY sales_per_week;

-- load a table back into memory after a restart
CREATE EXTENSION pg_prewarm;
SELECT pg_prewarm('sales');
```

This is not a replacement for Redis on a hot path. Every read and write is a SQL statement with a connection behind it, and there is no eviction when memory is full. It suits a cache that saves you an expensive query or an API call, and it saves you running a second service in a lab.

## Search

Full text search turns text into a list of normalized words (a `tsvector`), so "scaling" matches "scale". Keep the vector in a generated column and index it:

```sql
CREATE EXTENSION pg_trgm;
CREATE EXTENSION unaccent;

CREATE TABLE articles (
  id    serial PRIMARY KEY,
  title text,
  body  text,
  tsv   tsvector GENERATED ALWAYS AS
          (to_tsvector('english', coalesce(title, '') || ' ' || coalesce(body, ''))) STORED
);
CREATE INDEX articles_tsv_gin ON articles USING gin (tsv);
CREATE INDEX articles_title_trgm ON articles USING gin (title gin_trgm_ops);

INSERT INTO articles (title, body) VALUES
  ('Scaling Kubernetes deployments', 'Use the horizontal pod autoscaler to scale a deployment on CPU.'),
  ('PostgreSQL vacuum tuning', 'Autovacuum removes dead rows and keeps the tables healthy.'),
  ('Cooking rice', 'Rinse the rice and simmer it with water.');
```

Ranked search. `websearch_to_tsquery` reads the text like a search box:

```sql
SELECT title, round(ts_rank(tsv, q)::numeric, 3) AS rank
FROM articles, websearch_to_tsquery('english', 'scale deployment') q
WHERE tsv @@ q ORDER BY rank DESC;
```

```text
             title              | rank
--------------------------------+-------
 Scaling Kubernetes deployments | 0.271
```

Trigrams find text that looks similar, even with typos:

```sql
SELECT title, round(similarity(title, 'postgre vacum')::numeric, 3) AS sim
FROM articles WHERE title % 'postgre vacum' ORDER BY sim DESC;
```

```text
          title           |  sim
--------------------------+-------
 PostgreSQL vacuum tuning | 0.444
```

`unaccent` removes accents, so search works the same with and without them:

```sql
SELECT unaccent('Crème brûlée');       -- Creme brulee
```

[Vector search](#vector-search-with-pgvector) finds things by meaning, and full text search finds them by words. They work well together: filter with words, then order by distance, in one query.

## What changes when the operator runs it

The SQL stays the same. These points are about running it on CloudNativePG with more than one instance:

| Topic | What to know |
|-------|--------------|
| Which Service to use | Writes, queue workers (`pgmq`, `SKIP LOCKED`) and `CREATE EXTENSION` go to `cluster-demo-rw`. Read-only queries, such as vector search or full text search, can go to `cluster-demo-ro`, which only reaches the replicas. |
| Replicas and lag | A replica can be a little behind the primary, so a message or document written a moment ago may not be visible on `-ro` yet. Read your own writes from `-rw`. |
| Failover | When the primary fails the operator promotes a replica, and `-rw` follows it. Connections drop: workers must reconnect, and a `LISTEN` session must listen again and check the table, because notifications sent in between are lost. |
| Unlogged tables | They are not on the replicas, so a cache table is empty on a replica and after a failover. Do not keep a queue or anything you need in an unlogged table. |
| Durable queues | With `synchronous` replication (`synchronous.number` below `instances`), a commit waits for a replica, so an enqueued job survives the loss of the primary. It costs some latency on every write. |
| Pooler | A `Pooler` in transaction mode does not keep `LISTEN` or session `SET` values. Use `poolMode: session`, a direct connection, or `SET LOCAL` inside a transaction. A `SKIP LOCKED` claim is one statement, so it works in either mode. |
| Backups | Queue, document and vector tables are normal tables, so they are in the backups of the operator (they need an object store, see [Object storage](../../docs/utilities/object-storage.md)). Unlogged data is not WAL-logged, so do not count on it after a restore. |
| Memory | The demo cluster has 256Mi. Building an HNSW index on many rows, or searching many vectors, needs more: raise `resources` in the Cluster. |
| One database per use | Extensions and tables belong to one database. Use a `Database` resource per use case (`vectors`, `queue`) and a `DatabaseRole` for each application. |

## Choose

| Your project needs | Start with |
|--------------------|------------|
| "Find similar" over text, images or products | pgvector in the same database as the rows |
| A few job types, one team, full control | A `jobs` table with `SKIP LOCKED` |
| Visibility timeout, archive and metrics without writing them | pgmq |
| Many independent consumers that replay history, or very high volume | Kafka or NATS, not PostgreSQL |
| JSON documents next to relational tables | `jsonb` with a GIN index |
| Your existing MongoDB code to keep working | DocumentDB |
| Per-user settings or feature flags | `hstore` or `jsonb` |
| A cache for expensive queries or API calls | An unlogged table, with a sweep job |
| A search box over your own text | Full text search, plus `pg_trgm` for typos |
| A fast cache for a hot path, huge volume, eviction | Redis (not part of Kubewekend yet) |

## Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `extension "pgmq" is not available` | The extension files are not in the image | Use the SQL-only install above, or an extension image |
| `type "vector" does not exist` | `CREATE EXTENSION` ran in another database | Extensions are per database: add it to the `extensions` list of the right `Database` |
| `permission denied for schema pgmq` | The post-init SQL ran as a superuser | Run `grants.sql` for your application role |
| `expected 3 dimensions, not 2` | The embedding model does not match the column | Create the column with the dimension of the model |
| The post-init SQL did not run | `postInitApplicationSQLRefs` runs only at creation | Run the files yourself on an existing cluster |
| Filtered vector search returns too few rows | The approximate index returns its nearest rows first, then the `WHERE` removes them | `SET hnsw.iterative_scan = relaxed_order;` |
| A cache table is empty after a restart or failover | It is unlogged, by design | Rebuild it from the source, or use a normal table |
| A just-written row is missing on `-ro` | Replica lag | Read it from `-rw` |
| A `jsonb` query is slow | A scan reads every document | Add a GIN index for `@>`, `?` and `@?`, or an expression index for one field |
| `gin (doc jsonb_path_ops)` does not help a `?` query | That operator class does not support the `?` operator | Use the default `gin (doc)` |
| `REFRESH ... CONCURRENTLY` fails | The view has no unique index | Create one, as above |
| The DocumentDB client fails the TLS handshake | The lab certificate is self-signed | Add `tlsAllowInvalidCertificates=true` for the lab only, and use real certificates beyond it |

## Learn more

- [pgvector](https://github.com/pgvector/pgvector) and [pgmq](https://github.com/pgmq/pgmq)
- [CloudNativePG: declarative databases and extensions](https://cloudnative-pg.io/documentation/current/declarative_database_management/)
- [PostgreSQL: SELECT ... FOR UPDATE SKIP LOCKED](https://www.postgresql.org/docs/16/sql-select.html#SQL-FOR-UPDATE-SHARE) and [NOTIFY](https://www.postgresql.org/docs/16/sql-notify.html)
- [PostgreSQL: JSON functions and operators](https://www.postgresql.org/docs/16/functions-json.html) and [full text search](https://www.postgresql.org/docs/16/textsearch.html)
- [PostgreSQL: unlogged tables](https://www.postgresql.org/docs/16/sql-createtable.html#SQL-CREATETABLE-UNLOGGED)
- [DocumentDB](https://github.com/documentdb/documentdb) and [FerretDB](https://github.com/FerretDB/FerretDB)
- Back to [Operators](../../docs/utilities/operator.md)
