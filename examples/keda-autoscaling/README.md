# Autoscaling: the HPA first, then KEDA

Kubernetes can change the number of Pods of a workload by itself. This example starts with what Kubernetes does out of the box (the **HPA**, driven by CPU), shows where it stops, and then adds **KEDA** to scale on things the HPA cannot see: the clock, and the number of jobs waiting in a PostgreSQL table, including all the way down to zero Pods.

Suggested time: 45 minutes. It was run end to end on Kind (Kubernetes v1.36.4) with metrics-server v0.9.1, KEDA chart 2.21.1 (installed by the `scaling` tag) and CloudNativePG operator 1.31.0.

> [!NOTE]
>
> "Scaling" has three layers: more Pods (the HPA and KEDA, this example), bigger Pods (the Vertical Pod Autoscaler) and more nodes (the Cluster Autoscaler). Only the first one is covered here. A Kind cluster has a fixed set of nodes, so the third layer has nothing to add.

**Table of Content**
- [Autoscaling: the HPA first, then KEDA](#autoscaling-the-hpa-first-then-keda)
  - [What is in this folder](#what-is-in-this-folder)
  - [Before you start](#before-you-start)
  - [Part 1: the default HPA](#part-1-the-default-hpa)
    - [Where the HPA stops](#where-the-hpa-stops)
  - [Part 2: KEDA with a clock](#part-2-keda-with-a-clock)
  - [Part 3: KEDA with a queue](#part-3-keda-with-a-queue)
  - [HPA or KEDA?](#hpa-or-keda)
  - [Clean up](#clean-up)
  - [Troubleshooting](#troubleshooting)
  - [Learn more](#learn-more)

## What is in this folder

| Folder | What it has | Part |
|--------|-------------|------|
| `manifests/hpa/` | A CPU-hungry web app, an HPA and a load generator | [Part 1](#part-1-the-default-hpa) |
| `manifests/cron/` | A Deployment and a KEDA `ScaledObject` with a cron trigger | [Part 2](#part-2-keda-with-a-clock) |
| `manifests/queue/` | A small PostgreSQL cluster, queue workers and a `ScaledObject` that reads the queue | [Part 3](#part-3-keda-with-a-queue) |
| `manifests/namespace.yaml` | The `autoscaling-demo` namespace | |

Run the commands from this folder.

## Before you start

Enable what you need in `ansible/inventories/host_vars/master.yaml`:

```yaml
utilities:
  metricsServer:
    enable: true             # K3s and RKE2 already bundle metrics-server: Kind only
    kubeletInsecureTLS: true
  scaling:
    enable: true
    keda:
      enable: true
  operator:                  # only for Part 3, which needs a PostgreSQL cluster
    enable: true
    postgresql:
      enable: true
```

```bash
./scripts/setup.sh <distribution> utils metrics_server scaling operator
kubectl apply -f manifests/namespace.yaml
```

`<distribution>` is `kind`, `k3s` or `rke2`. On K3s and RKE2 leave `metrics_server` out of the command. Check that both metrics APIs are there:

```bash
kubectl get apiservice v1beta1.metrics.k8s.io v1beta1.external.metrics.k8s.io
kubectl top nodes
```

## Part 1: the default HPA

The **HorizontalPodAutoscaler** is part of Kubernetes. It reads the CPU or memory that Pods use from metrics-server, compares it with a target, and changes `replicas` of a Deployment. Nothing else needs to be installed.

```bash
kubectl apply -f manifests/hpa/web.yaml -f manifests/hpa/hpa.yaml -f manifests/hpa/load.yaml
kubectl get hpa web -n autoscaling-demo
```

```text
NAME   REFERENCE        TARGETS       MINPODS   MAXPODS   REPLICAS   AGE
web    Deployment/web   cpu: 3%/50%   1         5         1          49s
```

The target is **50% of the CPU request**, averaged over the Pods. That is why `web.yaml` sets `requests.cpu`: without a request the HPA has no percentage to compute and reports `<unknown>`.

```yaml
  minReplicas: 1
  maxReplicas: 5
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 50
```

Start the load: three small Pods that call the web app in a loop. Watch the HPA in another terminal:

```bash
kubectl scale deployment load -n autoscaling-demo --replicas=3
kubectl get hpa web -n autoscaling-demo -w
```

What happened in the test:

| Time after the load starts | Replicas |
|----------------------------|----------|
| 0 to 30 s | 1 (the HPA looks every 15 seconds and the Pods need a moment to start) |
| about 60 s | 4 |
| about 75 s | 5 (the maximum) |

Now stop the load, and watch it scale back down:

```bash
kubectl scale deployment load -n autoscaling-demo --replicas=0
```

It stayed at 5 for about two minutes, then went to 2 and then 1. The HPA waits before it removes Pods, so a short dip in traffic does not make it flap. `behavior.scaleDown.stabilizationWindowSeconds` controls the wait. The default is **300 seconds**, and `hpa.yaml` sets 60 so the lab is short.

```bash
kubectl describe hpa web -n autoscaling-demo | sed -n '/Events:/,$p'
```

```text
Normal  SuccessfulRescale  New size: 4; reason: cpu resource utilization (percentage of request) above target
Normal  SuccessfulRescale  New size: 5; reason: cpu resource utilization (percentage of request) above target
Normal  SuccessfulRescale  New size: 2; reason: All metrics below target
Normal  SuccessfulRescale  New size: 1; reason: All metrics below target
```

The `FailedGetResourceMetric` warnings in the first minute are normal: metrics-server has no number for a new Pod yet.

### Where the HPA stops

The HPA is the right tool for a web service whose load shows up as CPU. It cannot:

- **Go to zero.** `minReplicas` is at least 1 (scaling to zero is behind a feature gate that is not on by default), so an idle workload always costs a Pod.
- **See events.** CPU and memory are the only metrics it has. A queue with 10,000 waiting jobs and idle workers looks like a healthy workload. For other metrics you need a metrics adapter that you install and write rules for.
- **Follow the clock.** It cannot scale up at 08:00 because people come in.

## Part 2: KEDA with a clock

**KEDA** (Kubernetes Event-driven Autoscaling) fills these gaps. It does not replace the HPA: it sits on top of it.

| Piece | What it does |
|-------|--------------|
| `keda-operator` | Watches your `ScaledObject`, and moves a workload between **0 and 1** Pods itself |
| `keda-operator-metrics-apiserver` | Gives Kubernetes the external metric (for example "open jobs") |
| the HPA that KEDA creates | Does the scaling between **1 and N**, with the external metric |
| a **scaler** (`cron`, `postgresql`, `prometheus`, `kafka`, ...) | Reads one source of truth. There are many of them |

You write one `ScaledObject`, and KEDA creates an HPA named `keda-hpa-<name>` for you. Do not create your own HPA for the same Deployment: the two would fight.

The first trigger is `cron`, which needs nothing else installed:

```bash
kubectl apply -f manifests/cron/office.yaml -f manifests/cron/scaledobject.yaml
kubectl get scaledobject,hpa -n autoscaling-demo
```

```yaml
spec:
  scaleTargetRef:
    name: office
  minReplicaCount: 0      # outside the window: nothing runs
  maxReplicaCount: 3
  cooldownPeriod: 30
  triggers:
    - type: cron
      metadata:
        timezone: UTC
        start: "0 8 * * 1-5"
        end: "0 18 * * 1-5"
        desiredReplicas: "3"
```

Between 08:00 and 18:00 UTC on weekdays this keeps three replicas, and outside it none. When the test ran (09:18 UTC on a Tuesday) it was inside the window, so the Deployment had **3 replicas**. KEDA also created the `keda-hpa-office` HPA.

To see both edges without waiting for the morning, change the window to start in the next minute and end three minutes later:

```bash
S=$(date -u -d '+1 minute' +%M); E=$(date -u -d '+3 minutes' +%M)
sed -E "s|start: \"0 8 \* \* 1-5\"|start: \"$S * * * *\"|; s|end: \"0 18 \* \* 1-5\"|end: \"$E * * * *\"|" \
  manifests/cron/scaledobject.yaml | kubectl apply -f -
watch -n 5 kubectl get deploy office -n autoscaling-demo
```

The Deployment went from 3 to **0** (the window had not started), back to **3** when it opened, and to **0** again after it closed. Put the real hours of your own team in `start` and `end` and set `timezone` to yours.

## Part 3: KEDA with a queue

This is the case the HPA cannot do at all. A group of workers takes jobs from a table in PostgreSQL. With no jobs there should be no Pod, and with many jobs there should be many. KEDA reads the number of open jobs with a SQL query.

It uses the pattern of the [PostgreSQL beyond tables](../postgresql-beyond-tables/README.md) example: workers claim a job with `FOR UPDATE SKIP LOCKED`, so two workers never get the same one.

Create the database. The first resource is a small CloudNativePG cluster, with a `jobs` table created when it starts:

```bash
kubectl delete -f manifests/cron/scaledobject.yaml -f manifests/cron/office.yaml --ignore-not-found
kubectl apply -f manifests/queue/jobs-db.yaml
kubectl wait --for=condition=Ready cluster/jobs-db -n autoscaling-demo --timeout=300s
```

Then the workers, and the two KEDA resources:

```bash
kubectl apply -f manifests/queue/worker.yaml -f manifests/queue/triggerauthentication.yaml -f manifests/queue/scaledobject.yaml
kubectl get scaledobject worker -n autoscaling-demo
```

```text
NAME     SCALETARGETKIND      SCALETARGETNAME   MIN   MAX   READY   ACTIVE   FALLBACK   PAUSED   TRIGGERS     AUTHENTICATIONS   AGE
worker   apps/v1.Deployment   worker            0     5     True    False    False      False    postgresql   jobs-db-auth      21s
```

`ACTIVE` is `False` and the Deployment has `0` Pods: there is no work. The three parts of the setup:

| File | What it does |
|------|--------------|
| `worker.yaml` | A Deployment with `replicas: 0`. Each Pod claims a job, takes 10 seconds to "work", marks it `done`, and repeats. On SIGTERM it finishes the current job before it exits |
| `triggerauthentication.yaml` | Tells KEDA how to log in: the `uri` key of the Secret `jobs-db-app`, which CloudNativePG made for the application user |
| `scaledobject.yaml` | The rule: scale `worker` between 0 and 5, from the result of one query |

The rule is the query and a target:

```yaml
  triggers:
    - type: postgresql
      authenticationRef:
        name: jobs-db-auth
      metadata:
        query: "SELECT COUNT(*) FROM jobs WHERE status IN ('queued', 'running')"
        targetQueryValue: "4"             # one worker for every 4 open jobs
        activationTargetQueryValue: "0"   # any value above 0 wakes the workers up from zero
```

The query counts the jobs that are waiting **and** the jobs that a worker is running. If it counted only the waiting ones, KEDA would stop the workers while they still held a job.

Add 24 jobs and watch:

```bash
kubectl exec -n autoscaling-demo jobs-db-1 -c postgres -- psql -d jobs -c \
  "insert into jobs (payload) select 'job ' || g from generate_series(1,24) g"

watch -n 5 kubectl get deploy worker -n autoscaling-demo
kubectl exec -n autoscaling-demo jobs-db-1 -c postgres -- psql -d jobs -c \
  "select status, count(*) from jobs group by status"
```

What the test showed:

| Time after the insert | Workers | Jobs |
|-----------------------|---------|------|
| 10 s | 0 | 24 queued |
| 20 s | 4 | 20 queued, 4 running |
| 40 s | 5 | 8 done, 11 queued, 5 running |
| 80 s | 5 | 24 done |
| about 100 s | **0** | 24 done |

The workers appeared 10 to 20 seconds after the jobs did (`pollingInterval: 5` seconds plus the time to start Pods). All 24 jobs ended as `done`, none ran twice, and about 20 seconds after the last one (`cooldownPeriod: 30`) the Deployment went back to **0**.

> [!NOTE]
>
> The `ScaledObject` here asks the database every 5 seconds, and that query runs against the same PostgreSQL as your data. Keep it a cheap `COUNT` on an indexed column (the `jobs_open_idx` partial index in `jobs-db.yaml` does that). The default `pollingInterval` is 30 seconds, and `cooldownPeriod` is 300: both were shortened so the lab is quick.

## HPA or KEDA?

| | HPA | KEDA |
|---|-----|------|
| Needs installing | No, it is in Kubernetes | Yes (`scaling` tag) |
| Scales on | CPU and memory, through metrics-server | A scaler: queue length, SQL result, cron, Prometheus, Kafka and more |
| Minimum replicas | 1 | 0 |
| Wakes a workload up from zero | No | Yes |
| Best for | A web service whose load shows up as CPU | Workers, batch jobs, anything driven by events or the clock |

You can also use KEDA for the CPU case (`type: cpu` is a trigger), but it only has value once you need zero or an event. For a plain web service, the HPA is enough and has one thing less to run.

## Clean up

```bash
kubectl delete namespace autoscaling-demo
```

This removes the workloads, the `ScaledObject` resources (and with them the HPAs that KEDA made) and the PostgreSQL cluster.

## Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| The HPA shows `<unknown>/50%`, and the events say it has no metrics | metrics-server is not installed or not ready, or the Pod has no CPU request | Install the `metrics_server` tag (Kind), and set `requests.cpu` |
| The `keda-hpa-*` HPA shows `<unknown>/4 (avg)` and `MINPODS 1` while the workload is at 0 | Normal: with no Pod there is nothing to average, and KEDA handles the zero itself | Look at `kubectl get scaledobject`, not at the HPA |
| `ACTIVE` stays `False` while jobs are waiting | KEDA cannot run the query, or it returns 0 | `kubectl describe scaledobject worker`, and run the same query by hand in `psql` |
| Workers start, but jobs stay `queued` | The workers cannot log in | `kubectl logs deploy/worker`, and check the Secret `jobs-db-app` |
| It scales up, but slowly | `pollingInterval` is long, or the Pods take time to start | Lower the polling interval, or keep one warm Pod with `minReplicaCount: 1` |
| Two autoscalers fight over the same Deployment | An HPA of your own plus a `ScaledObject` | Delete your HPA: KEDA creates the one it needs |

## Learn more

- [KEDA scalers](https://keda.sh/docs/latest/scalers/) and the [PostgreSQL scaler](https://keda.sh/docs/latest/scalers/postgresql/)
- [Horizontal Pod Autoscaling](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/)
- Next: back up the database of Part 3 with [PostgreSQL backup and restore](../postgresql-backup-restore/README.md)
