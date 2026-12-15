---
title: Utilities
description: "Install Kubernetes utilities with one command: cert-manager, dashboards, Longhorn, Vault or OpenBao, Argo CD or Flux, Kyverno, LGTM monitoring and Istio."
nav_order: 3
has_children: true
permalink: /docs/utilities/
---

# Kubernetes utilities
{: .no_toc }

Add platform tools to any Kubewekend cluster with one command. Each utility is an Ansible tag in [`k8s-utilities-playbook.yaml`]({{ site.repo_url }}/blob/main/ansible/k8s-utilities-playbook.yaml), configured by a block under `utilities:` in [`master.yaml`]({{ site.repo_url }}/blob/main/ansible/inventories/host_vars/master.yaml).
{: .fs-5 .fw-300 }

1. TOC
{:toc}

## How it works

```bash
# every tag, its options, what is in development, current values
./scripts/setup.sh <kind|k3s|rke2> utils --list
# install one or more utilities
./scripts/setup.sh <kind|k3s|rke2> utils <tag> [<tag> ...]
./scripts/setup.sh k3s utils storage secret_management --dry-run
```

- A tag only installs when its block is enabled: `utilities.<key>.enable: true`. The CLI warns about disabled tags and rejects unknown ones.
- Options are read from the same block, for example `utilities.storage.type: longhorn`.
- `utils --list` and `config show` print the current values, so you can check the configuration before running anything.

## Available utilities

| Tag | Installs | Main options | Guide |
|-----|----------|--------------|-------|
| `ingress_test` | Test nginx Deployment + Service + Ingress | `ingressClass: traefik`, `host` | [Test deployments](#test-deployments) |
| `apigateway_test` | Test Gateway + HTTPRoute (Gateway API) with weighted routing | `gatewayClass: traefik`, `host` | [Test deployments](#test-deployments) |
| `certmanager` | cert-manager | `selfSignedIssuer` (local CA for `*.kubewekend.local`) | |
| `dashboard` | A Kubernetes dashboard; Rancher also works as an authentication proxy for `kubectl` | `type`: `headlamp`, `kubernetes-dashboard`, `rancher` (needs `certmanager`) | [Dashboard]({% link docs/utilities/dashboard.md %}) |
| `storage` | Longhorn or local-path-provisioner, plus a PVC test | `type`: `longhorn`, `local-path`; `test.enable` | [Storage]({% link docs/utilities/storage.md %}) |
| `secret_management` | Vault or OpenBao | `type`: `vault`, `openbao`; `config.mode`: `dev`, `standalone`; `config.injector` | [Secret management]({% link docs/utilities/secret-management.md %}) |
| `k8s_extensions` | Reflector, Reloader, External Secrets Operator | one `enable` per extension | |
| `gitops` | Argo CD (+ Image Updater, extensions) or Flux (+ Weave GitOps UI); Kargo | `type`: `argocd`, `flux`; `kargo.enable` | [GitOps]({% link docs/utilities/gitops.md %}) |
| `security` | Kyverno or OPA Gatekeeper policy engine | `policy.type`: `kyverno`, `opa-gatekeeper` | [Admission policies]({% link examples/admission-policies/README.md %}) |
| `monitoring` | kube-prometheus-stack (Prometheus, Grafana, Alertmanager), Alloy, Loki, Tempo, Pyroscope (LGTM) | `storageClassName` (one StorageClass for every PVC of the stack, empty = cluster default), `prometheus` (`scraping`, storage), `grafana` (`ingress`, `persistence`, `operator`), `apm` / `logging` / `tracing` / `profiling` `.enable` | [LGTM example]({% link examples/lgtm-testing/README.md %}) |
| `service_mesh` | Istio: `base`, `istiod`, `cni` and `ztunnel`, so the sidecar and ambient data planes work together | none: only `enable` | [Istio case studies]({% link examples/istio-case-studies/README.md %}) |
| `csi` | Extra storage drivers: the NFS CSI driver and COSI (object storage interface) | `storage.csi.enable`, `csi.nfs`, `csi.cosi` | [Buckets with COSI]({% link examples/object-storage-cosi/README.md %}) |
| `metrics_server` | metrics-server for `kubectl top` and the HPA (Kind only: K3s and RKE2 already bundle it) | `enable`, `kubeletInsecureTLS` | [Autoscaling with HPA and KEDA]({% link examples/keda-autoscaling/README.md %}) |
| `scaling` | KEDA (event-driven autoscaling) | `keda.enable` | [Autoscaling with HPA and KEDA]({% link examples/keda-autoscaling/README.md %}) |
| `idp` | Crossplane, the control plane for an internal developer platform | `crossplane.enable` | |
| `object_storage` | An S3-compatible object store: Garage or SeaweedFS | `type`: `garage`, `seaweedfs`; `storageClassName`, `ingressClass`; hosts per type | [Object storage]({% link docs/utilities/object-storage.md %}) |
| `operator` | CloudNativePG (PostgreSQL) and the OpenSearch operator, each with an optional small demo cluster | `postgresql.enable`, `opensearch.enable`, `postgresql.demo`, `opensearch.demo` | [Operators]({% link docs/utilities/operator.md %}), [demo clusters](#operator-demo-clusters) |

Pinned chart versions are listed in [Versions]({% link docs/reference/versions.md %}).

## Test deployments

Kubewekend ships small workloads that prove a feature works end to end. Run them right after the feature they test:

| What to verify | Command | Check |
|----------------|---------|-------|
| Ingress routing (Traefik) | `utils ingress_test` | `kubectl get ingress -A`, then open `utilities.ingressTestDeployment.host` |
| Gateway API routing | `utils apigateway_test` | `kubectl get gateway,httproute -A`, then open `utilities.apiGatewayTestDeployment.host` |
| Storage provisioning | `utils storage` with `storage.test.enable: true` | `kubectl get pvc test-storage-pvc` is `Bound`, Pod `volume-test` is `Running` |

## Operator demo clusters

With an operator enabled, `demo.enable: true` also applies a small demo cluster. Each one is rendered from a template in
`ansible/templates/`, copied to the host home directory and applied with `kubectl apply -f`, into its own namespace.
The command only applies the manifest and does not wait, so the cluster needs a few minutes to become ready.

| Operator | Template | Defaults in `master.yaml` | Check |
|----------|----------|---------------------------|-------|
| `postgresql` (CloudNativePG) | `cnpg-demo.yaml.j2` | namespace `postgresql-demo`, 1 instance, 1Gi storage, 256Mi memory, no synchronous replication | `kubectl get cluster.postgresql.cnpg.io -n postgresql-demo` |
| `opensearch` (OpenSearch operator) | `opensearch-demo.yaml.j2` | namespace `opensearch-demo`, 1 node with 1Gi memory, 1 Dashboards replica | `kubectl get opensearchcluster.opensearch.org -n opensearch-demo` |

Tune the cluster under `operator.postgresql.demo` and `operator.opensearch.demo`. Synchronous replication on PostgreSQL
needs more instances than `synchronous.number`. For OpenSearch, the operator generates a random password for the
`admin` user and keeps it in the Secret `<name>-admin-password` of the demo namespace. Dashboards uses the same login:

```bash
kubectl get secret opensearch-demo-admin-password -n opensearch-demo -o jsonpath='{.data.password}' | base64 -d
```

## In development

Nothing at the moment: every option of a supported tag in `master.yaml` is read by the playbook. When an option is
documented there before the playbook reads it, `utils --list` shows it as "in dev".

Features that Kubewekend does not support (DNS, global load balancing, backup, chaos engineering, schedulers, workflows,
rollouts, GPU, Dex and other identity providers, Pinniped and Falco) are kept as comments in `master.yaml` for reference.
