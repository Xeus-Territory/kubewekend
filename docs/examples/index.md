---
title: Examples
description: "Hands-on Kubernetes examples for Kubewekend clusters: Istio service mesh labs, an LGTM observability app, Argo CD GitOps labs, PostgreSQL beyond tables, PostgreSQL backup and restore, HPA and KEDA autoscaling, admission policies, and buckets with COSI."
nav_order: 4
has_children: true
permalink: /docs/examples/
---

# Examples
{: .no_toc }

Ready-made workloads to practise on a Kubewekend cluster. Each example lists the utilities it needs.
{: .fs-5 .fw-300 }

| Example | What you practise | Needs | Docs |
|---------|-------------------|-------|------|
| **Istio case studies** | A service mesh in four labs: sidecar vs ambient, mTLS and authorization, ingress and egress gateways, a two-cluster multi-network mesh | Kind, no ingress controller (the labs bring their own cluster config) | [Read here]({% link examples/istio-case-studies/README.md %}) |
| **LGTM observability app** | Traces, logs, metrics and profiles from one app (FastAPI + PostgreSQL), correlated in Grafana | `utils monitoring` | [Read here]({% link examples/lgtm-testing/README.md %}) |
| **Argo CD labs** | GitOps in five labs: App of Apps and AppProjects, Application vs ApplicationSet, Image Updater, a hub and spoke pair with argocd-agent, and the PKI and mTLS behind it built with OpenSSL | Kind (the labs bring their own cluster config) | [Read here]({% link examples/argocd-apps/labs/README.md %}) |
| **PostgreSQL beyond tables** | Use one CloudNativePG cluster for more than tables: vector search (pgvector), queues (pgmq, `SKIP LOCKED`), documents (`jsonb`, DocumentDB), key-value, cache and search, and what the operator changes for each | `utils operator` with PostgreSQL and its demo enabled | [Read here]({% link examples/postgresql-beyond-tables/README.md %}) |
| **PostgreSQL backup and restore** | Back up a CloudNativePG cluster to Garage or SeaweedFS (base backup and WAL), restore to a point just before a mistake, and recover from a lost cluster | `utils certmanager object_storage operator` (Garage or SeaweedFS) | [Read here]({% link examples/postgresql-backup-restore/README.md %}) |
| **Autoscaling with HPA and KEDA** | The default HPA on CPU, then KEDA: a cron trigger and workers that scale from zero on the length of a PostgreSQL job queue | `utils metrics_server scaling operator` | [Read here]({% link examples/keda-autoscaling/README.md %}) |
| **Admission policies** | The same four popular rules as ValidatingAdmissionPolicy and as Kyverno, plus what only Kyverno does (mutate, generate) and what happens when the engine is down | `utils security` for Kyverno (VAP needs nothing) | [Read here]({% link examples/admission-policies/README.md %}) |
| **Buckets with COSI** | Ask for a bucket and a key with `BucketClaim` and `BucketAccess`: a real driver for SeaweedFS, and the by-hand equivalent for Garage (no official driver) | `utils storage csi object_storage` (SeaweedFS or Garage) | [Read here]({% link examples/object-storage-cosi/README.md %}) |

> [!TIP]
>
> Install the utility an example needs first, then follow its README. Each example also runs with Docker Compose or plain manifests, so you can read the code before deploying it.
