# Example ideas

Notes for the next articles and labs. This file is not published on the site (it is in the `exclude` list of `_config.yml`). Pick an idea, then follow the conventions at the end.

"Tags" are the `./scripts/setup.sh <distribution> utils <tag>` tags the lab needs.

**Table of Content**
- [Example ideas](#example-ideas)
  - [Utilities that have no example yet](#utilities-that-have-no-example-yet)
  - [Topics the stack does not cover yet](#topics-the-stack-does-not-cover-yet)
  - [Suggested order](#suggested-order)
  - [Tracks](#tracks)
    - [Observability](#observability)
    - [Delivery and traffic](#delivery-and-traffic)
    - [Security and identity](#security-and-identity)
    - [Platform engineering](#platform-engineering)
    - [Data and storage](#data-and-storage)
    - [Cluster operations](#cluster-operations)
    - [Scheduling and AI workloads](#scheduling-and-ai-workloads)
    - [Reliability and troubleshooting](#reliability-and-troubleshooting)
    - [Extending Kubernetes](#extending-kubernetes)
  - [Considered and skipped](#considered-and-skipped)

## Utilities that have no example yet

| Idea | Tags | What the lab shows | Notes |
|------|------|--------------------|-------|
| **Secrets end to end** | `secret_management`, `k8s_extensions` | OpenBao (or Vault) holds a secret, External Secrets turns it into a Kubernetes Secret, Reloader restarts the Pods when it changes, Reflector copies it to another namespace | Four tools of the stack that nobody sees working together. Best value for the least new machinery |
| **Progressive delivery** | `gitops`, `monitoring`, and a traffic router (see `ingress_test`, `apigateway_test`) | A canary release with Argo Rollouts on Traefik or Gateway API, stopped by a failing Prometheus query | The `argo-rollouts` chart is already in `examples/argocd-apps/manifests/` and has no lab. Natural sequel of the Argo CD labs |
| **Promotion with Kargo, or GitOps with Flux** | `gitops` | Kargo: promote one version from dev to prod. Flux: the same App of Apps idea with Kustomization and HelmRelease | Pick one. Flux fits "an alternative to Argo CD", Kargo fits "after Argo CD" |
| **A platform API with Crossplane** | `idp`, `operator`, `object_storage` | A `Database` or `Bucket` claim that creates a CloudNativePG cluster or a COSI bucket | Builds on the PostgreSQL and COSI examples. Nothing else in the repo uses Crossplane |
| **Scrape your own apps with ServiceMonitor and PodMonitor** | `monitoring` | A small app that exposes `/metrics`, a `ServiceMonitor` for it and a `PodMonitor` for Pods that have no Service. Check the targets in the Prometheus UI, query the metrics with PromQL (`rate`, `histogram_quantile`), then build a Grafana dashboard from them | With the chart defaults that the values template keeps, Prometheus only selects monitors that carry the label `release: kube-prometheus-stack` (`serviceMonitorSelectorNilUsesHelmValues` and `podMonitorSelectorNilUsesHelmValues` are `true`): the first monitor people write is silently ignored. Also cover port names versus numbers and the namespace selectors. Good second half: scrape the tools of the other examples (CloudNativePG, KEDA, Kyverno, Traefik), and check each chart's values for a ServiceMonitor or PodMonitor switch. Do it before Alerting and SLOs and Progressive delivery, which both need metrics |
| **Alerting and SLOs** | `monitoring` | A `PrometheusRule`, Alertmanager routing, an SLO with a burn-rate alert, and a deliberately broken app | The LGTM example covers collecting data, not what happens when it breaks |
| **TLS and traffic** | `certmanager`, `apigateway_test` | Real certificates, HTTP to HTTPS redirect, weighted and header-based routing with Gateway API | Today it only exists as a test deployment |
| **Argo Workflows and Argo Events** | `gitops` | A Workflow that builds and tests something, a webhook that triggers it, and a retry on a failing step | The `argo-workflow` chart is already in `examples/argocd-apps/manifests/` and has no lab. The CI half of the GitOps story |
| **Search with OpenSearch** | `operator` | Index documents, query, run an aggregation, and see what the operator changes | Mirrors "PostgreSQL beyond tables" for the other operator |
| **Volume operations** | `storage`, `csi` | Snapshot, restore and expand a Longhorn volume, and use an NFS volume from two Pods | Could end with a volume backup to the object store |

## Topics the stack does not cover yet

| Idea | What it needs | Notes |
|------|---------------|-------|
| **NetworkPolicy and RBAC** | Nothing new | The biggest hole in the security story. NetworkPolicy is enforced by the CNI, not by Kubernetes: plain Flannel does not enforce it, Canal, Calico and Cilium do. The lab must say which CNI it needs, and be tested on it |
| **Cluster lifecycle** | A K3s or RKE2 cluster (Vagrant) | etcd backup and restore, draining a node, a version upgrade. What people forget to practise |
| **Cluster backup with Velero** | A new utility | Back up objects and volumes to Garage or SeaweedFS. Fits the object-storage work, but adding a utility is a bigger decision than an example |
| **Runtime security** | Re-enable the commented block in `master.yaml` | Falco or Tetragon are commented out under `security`. A lab would need the tag back and its own pins |
| **Single sign-on** | Re-enable the archived Dex step in the playbook | Dex is archived in the playbook. Rancher as an authentication proxy exists in `dashboard` |
| **Virtual clusters with vCluster** | A Helm install, or a new utility | Not in the stack. Multi-tenancy with one cluster per team, without one VM set per team. Pairs with the NetworkPolicy and RBAC lab (namespaces are the weaker boundary it improves on) |
| **A custom scheduler** | Nothing new (a multi-node Kind or Vagrant cluster) | Not in the stack. Teaches how a Pod gets its node, which makes every other scheduling topic (affinity, taints, GPUs) easier. Can be done with profiles only, no Go code |
| **GPU sharing with HAMi (vGPU)** | A node with an NVIDIA GPU, the NVIDIA driver and container toolkit | Not in the stack, and the Kubewekend VMs have no GPU: this is the only idea that needs special hardware. Say so at the top of the article |
| **MLOps with MLflow and Kubeflow** | Enough memory for a heavy install; a GPU is optional | Not in the stack. Experiment tracking and a model registry (MLflow), pipelines, tuning and serving (Kubeflow). The full Kubeflow install is large, so plan for the standalone components |
| **Troubleshooting lab** | Nothing new | Break and fix: the ten failures every operator meets. No tool beyond `kubectl` |
| **Resource management** | Nothing new (Prometheus helps) | Requests, limits, QoS, quotas, disruption budgets. What the scheduler and the OOM killer do with them |
| **OpenTelemetry end to end** | `monitoring` (Tempo, Loki) plus the OpenTelemetry operator | The pipeline from app to trace. The LGTM example collects data but does not teach the pipeline |
| **A local LLM on the cluster** | Memory and disk, no GPU | Ollama gives the kagent lab a model that keeps data in the cluster |
| **Image signing and verification** | A registry; Kyverno | Sequel of the admission-policies example |
| **Vulnerability scanning with Trivy Operator** | `monitoring` for the dashboard | Scan reports as Kubernetes resources |
| **eBPF networking with Cilium and Hubble** | A cluster created with another CNI | Flows and L7 policy. A bigger step than NetworkPolicy and RBAC, because the CNI is chosen at creation |
| **Chaos engineering** | `monitoring` | Makes the alerts of the Alerting lab earn their keep |
| **Cost visibility with OpenCost** | `monitoring` | Light to run. On Kind the numbers are artificial, so the lesson is the model |
| **Private registry and pull-through cache** | Nothing new | Also speeds up every other lab on throwaway clusters |
| **Write a small operator** | Go and kubebuilder on your machine | Explains how the dozen operators of the repo work |
| **CRD validation with CEL** | Nothing new | Sequel of the ValidatingAdmissionPolicy example, and a gentle start to the operator lab |
| **Developer inner loop** | Nothing new | Skaffold, Tilt or Telepresence. A weak fit, the stack has no equivalent yet |
| **AI agents with kagent** | An LLM API key (or a local model) | Not in the stack. The agent talks to an external or local model, so decide what data it may see before the lab |

## Suggested order

The order follows value and prerequisites, not difficulty (the level of each idea is in [Tracks](#tracks)).

1. **Secrets end to end**: best value for the least new machinery.
2. **ServiceMonitor and PodMonitor**: the first of the Prometheus and Grafana track, and a prerequisite of 4 and 5.
3. **TLS and traffic**: a prerequisite of 4.
4. **Progressive delivery**: needs 2 (a metric to judge the canary) and 3 (a router to shift traffic).
5. **Alerting and SLOs**: needs 2.
6. **NetworkPolicy and RBAC**: the biggest hole in the security story.
7. **Crossplane**: builds on the PostgreSQL and COSI examples.
8. **vCluster**: after 6, because it builds on the isolation basics (RBAC, NetworkPolicy, quotas).
9. **A custom scheduler**: needs a cluster with at least three nodes, nothing else.
10. **kagent**: after 2 and 5, because the agent is most useful reading metrics and alerts.
11. **MLOps with MLflow and Kubeflow**: after 2 (metrics) and the PostgreSQL and object-storage examples, which it reuses as backend store and artifact store.
12. **HAMi (vGPU)**: last, because it needs hardware that the stack does not provide.
13. **Troubleshooting lab**: no prerequisites and no new tool. Can be written at any time, and is a good first article.
14. **Argo Workflows and Argo Events**: after 4, because it is the CI that feeds the delivery.
15. **OpenTelemetry end to end**: after 2.
16. **Resource management**: before 9 if you want the scheduler lab to make sense.
17. **Image signing, then Trivy Operator**: after the admission-policies example. A private registry helps.
18. **A local LLM**: before 10 if you have no API key.
19. **Chaos engineering**: after 5, because it needs alerts to prove anything.
20. Everything else, by interest. The ideas that were weighed and left out are in [Considered and skipped](#considered-and-skipped).

## Tracks

Every idea has a **level** and a **challenge**:

- **Starter**: one tool, about an hour.
- **Intermediate**: two or three tools working together.
- **Advanced**: you cause a failure, then recover from it.
- The **challenge** is a stretch goal to add once the main lab works. It is the part readers remember.

None of these ideas has been built or tested yet. The references were checked to exist, not read in depth.

### Observability

Metrics only help when you collect them, query them and act on them. The track follows that line: scrape, then alert.

**Scrape your own apps with ServiceMonitor and PodMonitor** (Starter)

- Concept: the Prometheus Operator turns each `ServiceMonitor` and `PodMonitor` into scrape configuration. A `ServiceMonitor` selects Services by label and port name. A `PodMonitor` selects Pods directly, so it works for Pods that have no Service.
- Challenge: write a monitor that Prometheus ignores, and find out why from the Prometheus UI (Status, then Targets and Service Discovery). Then drop a high-cardinality label with `metricRelabelings` and compare the number of series before and after. Ship the Grafana dashboard as a ConfigMap instead of clicking it together.
- References: [Prometheus Operator: getting started](https://prometheus-operator.dev/docs/developer/getting-started/), [API reference](https://prometheus-operator.dev/docs/api-reference/api/), [PromQL basics](https://prometheus.io/docs/prometheus/latest/querying/basics/), [histograms and summaries](https://prometheus.io/docs/practices/histograms/), [Grafana provisioning](https://grafana.com/docs/grafana/latest/administration/provisioning/)

**Alerting and SLOs** (Intermediate)

- Concept: alert on symptoms that users feel (how fast the error budget burns), not on causes (a CPU graph). A fast-burn and a slow-burn alert on two time windows catch both a sudden outage and a slow leak.
- Challenge: make the app return errors on purpose, watch the fast-burn alert fire and reach a receiver (a webhook is enough), then silence it and add an inhibition rule so one outage does not page ten times. Generate the rules with a tool instead of writing them by hand, and compare.
- References: [Prometheus alerting overview](https://prometheus.io/docs/alerting/latest/overview/), [Google SRE Workbook: alerting on SLOs](https://sre.google/workbook/alerting-on-slos/), [Sloth](https://sloth.dev/), [Pyrra](https://github.com/pyrra-dev/pyrra)

**OpenTelemetry end to end** (Intermediate)

- Concept: OpenTelemetry fixes how applications emit traces, metrics and logs. The Collector receives, processes and exports them, and the operator can inject auto-instrumentation into a Pod from an annotation. Tempo stores the traces and Loki the logs.
- Challenge: instrument a sample app with the annotation alone (no code change) and find its trace in Grafana. Jump from a trace to the logs of the same request. Then add a Collector processor that drops the health-check spans and compare the volume. Stretch: tail sampling, keeping only slow or failed traces.
- Keywords: OTLP, Collector pipeline (receivers, processors, exporters), `Instrumentation` resource, auto-instrumentation, trace-to-logs, tail sampling.
- References: [OpenTelemetry operator](https://opentelemetry.io/docs/platforms/kubernetes/operator/), [automatic instrumentation](https://opentelemetry.io/docs/platforms/kubernetes/operator/automatic/), [Collector](https://opentelemetry.io/docs/collector/), [Tempo](https://grafana.com/docs/tempo/latest/)

### Delivery and traffic

How a change reaches users, and how traffic is shaped on the way.

**TLS and traffic** (Starter)

- Concept: cert-manager issues and renews certificates. The Gateway API describes the routes (`HTTPRoute`), and Traefik implements them. Weights and header matches give you canary routing without touching the application.
- Challenge: send traffic by header first, then by weights (90 and 10). Shorten the lifetime of a certificate and watch cert-manager renew it before it expires.
- References: [cert-manager](https://cert-manager.io/docs/), [Gateway API: HTTP routing](https://gateway-api.sigs.k8s.io/guides/http-routing/), [Gateway API: traffic splitting](https://gateway-api.sigs.k8s.io/guides/traffic-splitting/), [Traefik: Kubernetes Gateway provider](https://doc.traefik.io/traefik/routing/providers/kubernetes-gateway/)

**Promotion with Kargo, or GitOps with Flux** (Intermediate)

- Concept: Kargo moves a version ("freight") through stages, commits the result to Git, and works with Argo CD. Flux is another pull-based GitOps engine with its own resources (`Kustomization`, `HelmRelease`).
- Challenge: Kargo: promote to dev automatically and to prod only after an approval. Flux: rebuild the App of Apps of the Argo CD labs, then compare how each tool handles a change made by hand in the cluster.
- References: [Kargo](https://docs.kargo.io/), [Flux](https://fluxcd.io/flux/)

**Progressive delivery** (Advanced)

- Concept: Argo Rollouts replaces the rolling update of a Deployment with canary steps. An `AnalysisTemplate` runs a Prometheus query at each step, and a failing result aborts the release and rolls back by itself.
- Challenge: publish a version that returns errors, and watch the rollout stop at the first step with no human involved. Then add a manual approval step before the last one.
- References: [Argo Rollouts](https://argoproj.github.io/rollouts/), [Argo Rollouts on GitHub](https://github.com/argoproj/argo-rollouts)
- Keywords: `Rollout`, canary steps, `AnalysisTemplate`, `AnalysisRun`, traffic router, abort and rollback.

**Argo Workflows and Argo Events** (Intermediate)

- Concept: Argo Workflows runs a multi-step job as a graph of Pods (the `Workflow` resource). Argo Events turns something outside (a webhook, a schedule, a Git push) into a trigger. Together they are the CI that Argo CD does not provide.
- Challenge: a Workflow that tests and builds a small app, started by a webhook through an `EventSource` and a `Sensor`. Make one step fail on purpose and add a retry strategy. Add a `CronWorkflow`. Keep the artifacts in Garage or SeaweedFS, which the Workflows chart can use as its artifact store. Stretch: let the last step commit the new image tag to Git, which closes the loop with the Image Updater lab.
- Keywords: DAG and steps templates, `WorkflowTemplate`, `CronWorkflow`, artifact repository, `EventSource`, `Sensor`, retry strategy.
- References: [Argo Workflows](https://argoproj.github.io/workflows/), [Argo Workflows on GitHub](https://github.com/argoproj/argo-workflows), [Argo Events](https://argoproj.github.io/argo-events/)

**Private registry and pull-through cache** (Starter)

- Concept: a private registry holds your own images. A pull-through cache keeps copies of the public ones, so a throwaway cluster stops downloading the same images and stops hitting pull limits.
- Challenge: run a registry (the open source `distribution` one, or Harbor), push an image, and pull it from a Kind cluster. Add a pull-through cache for a public registry, delete the cluster, create it again, and compare the pull time. With Harbor, add a robot account and a vulnerability scan.
- Pitfalls to document: Kind nodes need a containerd registry configuration, and plain HTTP registries need an explicit setting.
- Keywords: containerd `hosts.toml`, registry mirror, pull-through proxy cache, robot account, `imagePullSecrets`.
- References: [Distribution registry](https://distribution.github.io/distribution/), [Harbor](https://goharbor.io/docs/)

### Security and identity

Who can read a secret, who can talk to whom, and who is allowed to do what.

**Secrets end to end** (Intermediate)

- Concept: keep the source of truth outside the cluster (OpenBao), copy it in with External Secrets, restart the consumers when it changes (Reloader), and share it across namespaces (Reflector).
- Challenge: rotate the secret in OpenBao and prove that the Pods restarted with no manual step. Then find out what the Pods and the synced Secret do when OpenBao is unreachable, and write down the answer.
- References: [External Secrets](https://external-secrets.io/latest/), [OpenBao](https://openbao.org/docs/), [Reloader](https://github.com/stakater/Reloader), [Reflector](https://github.com/emberstack/kubernetes-reflector)

**NetworkPolicy and RBAC** (Starter, then Intermediate)

- Concept: a default-deny `NetworkPolicy` plus small allow rules, and RBAC roles that grant the least that works. Pod Security Admission labels on a namespace add a third layer. NetworkPolicy only works if the CNI enforces it.
- Challenge: deny everything in a namespace, then open only the path from the app to its database, and prove both with a test Pod. Write a `Role` that lets one ServiceAccount read one ConfigMap and nothing else, and check it with `kubectl auth can-i`. Repeat the NetworkPolicy test on a CNI that does not enforce it, and see the difference.
- References: [Network policies](https://kubernetes.io/docs/concepts/services-networking/network-policies/), [RBAC](https://kubernetes.io/docs/reference/access-authn-authz/rbac/), [Pod Security Admission](https://kubernetes.io/docs/concepts/security/pod-security-admission/), [Network Policy Editor](https://editor.networkpolicy.io/)

**Runtime security** (Advanced)

- Concept: admission policies judge an object before it runs. Falco and Tetragon watch what a container does after it starts (system calls, files, network).
- Challenge: open a shell in a running container, read a sensitive file, and get an alert for each. Compare what the admission policy of the other example could and could not have stopped.
- References: [Falco](https://falco.org/docs/), [Tetragon](https://tetragon.io/docs/)

**Single sign-on** (Advanced)

- Concept: the API server trusts an OIDC issuer (Dex), so `kubectl` and the web tools can share one login, and group claims map to RBAC.
- Challenge: log in as two users in two groups, and bind each group to a different Role. Prove that one can delete a Pod and the other cannot.
- References: [Dex](https://dexidp.io/docs/), [Kubernetes: OpenID Connect tokens](https://kubernetes.io/docs/reference/access-authn-authz/authentication/#openid-connect-tokens)

**Image signing and verification** (Intermediate)

- Concept: a signature proves who built an image. cosign signs it and stores the signature in the registry next to the image, and Kyverno `verifyImages` checks it at admission. It adds one more rule to the admission-policies example.
- Challenge: sign an image with a key pair and deploy it. Try an unsigned one and read the denial. Then point a tag at a different image and see the check fail, and explain why a digest is stronger than a tag. Stretch: keyless signing, which needs an OIDC identity and internet access.
- Keywords: cosign, signature, digest against tag, `verifyImages`, attestation, SBOM, keyless.
- References: [cosign](https://docs.sigstore.dev/cosign/signing/overview/), [Kyverno: verify images](https://kyverno.io/docs/policy-types/cluster-policy/verify-images/)

**Vulnerability scanning with Trivy Operator** (Starter)

- Concept: Trivy Operator scans the workloads that run in the cluster and writes the findings as resources (`VulnerabilityReport`, `ConfigAuditReport`). Prometheus can scrape them and Grafana can show them.
- Challenge: deploy an old image, read its report with `kubectl`, and build a Grafana panel of critical findings by namespace (the ServiceMonitor lab shows how to scrape). Compare scanning at admission (blocks early, slows deploys) with scanning in the cluster (finds what appeared after deploy).
- Keywords: CVE, `VulnerabilityReport`, `ConfigAuditReport`, SBOM, severity, ignore file.
- References: [Trivy Operator](https://aquasecurity.github.io/trivy-operator/latest/), [Trivy](https://trivy.dev/)

**eBPF networking with Cilium and Hubble** (Advanced)

- Concept: Cilium is a CNI built on eBPF. Hubble shows every flow between Pods, and policies can look at the HTTP request (method and path), not only at ports.
- Challenge: create a Kind cluster without the default CNI, install Cilium, and watch the flows of an app in Hubble. Write a policy that allows `GET /api` and denies the rest, and compare it with a plain NetworkPolicy. Stretch: replace kube-proxy.
- Pitfalls to document: the CNI is chosen when the cluster is created, so this does not fit the Kubewekend distributions as they are. Check the kernel requirements first.
- Keywords: eBPF, `CiliumNetworkPolicy`, L7 policy, Hubble UI, flows, kube-proxy replacement.
- References: [Cilium](https://cilium.io/), [Cilium on GitHub](https://github.com/cilium/cilium), [Hubble](https://github.com/cilium/hubble), [Network Policy Editor](https://editor.networkpolicy.io/)

### Platform engineering

Turning the tools of the cluster into a small API for developers.

**A platform API with Crossplane** (Advanced)

- Concept: a `Composition` turns one small claim (`Database`) into many resources (a CloudNativePG cluster, its backup store and a Secret). Developers ask for what they need and never see the parts.
- Challenge: build the `Database` claim on top of the PostgreSQL examples and the COSI bucket, then delete the claim and decide what should happen to the data (the deletion policy). Break one part of the composition and read the status of the claim to find it.
- References: [Crossplane](https://docs.crossplane.io/)

**Virtual clusters with vCluster** (Intermediate)

- Concept: a namespace is a weak tenant boundary (shared API server, shared CRDs, shared cluster-wide objects). vCluster gives each tenant a virtual cluster with its own API server and data store, and a syncer that turns the tenant's Pods into ordinary Pods in one namespace of the host cluster. The tenant is an admin of its own cluster and has almost nothing on the host.
- Challenge: as the tenant, create a CRD, a ClusterRole and a namespace, and prove that the host sees none of them. Then find the tenant's Pod on the host (the syncer renames it) and look at what the host-side quota and NetworkPolicy do to it. Create two virtual clusters, make both install the same CRD at different versions, and see that they do not collide. Finish with one virtual cluster per team, created from a Crossplane claim.
- Check first: the project moves fast and I only read search results, not the current docs. Pin a version, and confirm the install command, the isolation options and the sync defaults in the documentation before writing the article.
- References: [vCluster docs](https://www.vcluster.com/docs), [vCluster on GitHub](https://github.com/loft-sh/vcluster), [CNCF: solving multi-tenancy challenges with vCluster](https://www.cncf.io/blog/2025/09/23/solving-kubernetes-multi-tenancy-challenges-with-vcluster), [Kubernetes: multi-tenancy](https://kubernetes.io/docs/concepts/security/multi-tenancy/)

### Data and storage

Data that must survive, and be searched, moved and restored.

**Search with OpenSearch** (Intermediate)

- Concept: the operator keeps the cluster in the shape of its manifest. A mapping decides how fields are indexed, and an aggregation answers questions that a plain query cannot.
- Challenge: index documents with a bad mapping, see the effect on a query, then fix it with a reindex. Change the number of nodes in the manifest and watch the operator roll the cluster.
- References: [OpenSearch](https://opensearch.org/docs/latest/), [OpenSearch Kubernetes operator](https://github.com/opensearch-project/opensearch-k8s-operator)

**Volume operations** (Intermediate)

- Concept: a volume can be expanded, snapshotted and restored into a new claim (VolumeSnapshots, a CSI feature). A shared NFS volume gives `ReadWriteMany` to Pods on different nodes.
- Challenge: snapshot a volume, delete the data, and restore the snapshot into a new PVC. Delete a Longhorn replica and watch the volume rebuild.
- References: [Longhorn](https://longhorn.io/docs/), [Volume snapshots](https://kubernetes.io/docs/concepts/storage/volume-snapshots/), [NFS CSI driver](https://github.com/kubernetes-csi/csi-driver-nfs)

**Cluster backup with Velero** (Advanced, needs a new utility)

- Concept: Velero backs up the Kubernetes objects and the volumes of a cluster to an object store. It is about the cluster, where the PostgreSQL example is about one database.
- Challenge: delete a whole namespace, then restore it from Garage or SeaweedFS and check that the application and its data come back.
- References: [Velero](https://velero.io/docs/)

### Cluster operations

What you do to the cluster itself, not to the applications on it.

**Cluster lifecycle** (Advanced)

- Concept: the state of a cluster lives in etcd, and the nodes can be drained, replaced and upgraded one at a time. A backup you have never restored is not a backup.
- Challenge: take an etcd snapshot, break the cluster on purpose, and restore from the snapshot. Drain a node that runs a Pod protected by a PodDisruptionBudget and see what blocks. Upgrade one minor version.
- References: [etcd: disaster recovery](https://etcd.io/docs/v3.5/op-guide/recovery/), [Safely drain a node](https://kubernetes.io/docs/tasks/administer-cluster/safely-drain-node/), [RKE2: backup and restore](https://docs.rke2.io/datastore/backup_restore), [K3s: backup and restore](https://docs.k3s.io/datastore/backup-restore), [kubeadm upgrade](https://kubernetes.io/docs/tasks/administer-cluster/kubeadm/kubeadm-upgrade/) (background only: K3s and RKE2 have their own upgrade steps)

### Scheduling and AI workloads

How a Pod gets its node, and how that grows into GPUs and agents. The first idea is the base of the other two.

**A custom scheduler** (Intermediate)

- Concept: the scheduler filters the nodes that can run a Pod, then scores the rest. Both steps are plugins on extension points of the scheduling framework. A `KubeSchedulerConfiguration` can hold several profiles, and a Pod picks one with `spec.schedulerName`. You can change behaviour (spread against pack) with configuration only, and write Go plugins when that is not enough.
- Challenge: on a cluster with three nodes, add a second profile that packs Pods (the `MostAllocated` scoring strategy of `NodeResourcesFit`) next to the default one that spreads them, deploy ten identical Pods with each, and compare where they land. Then run a second scheduler as its own Deployment, point a Pod at a name that does not exist and watch it stay `Pending` with no event, and explain why. Advanced stretch: try the gang scheduling (co-scheduling) plugin of `scheduler-plugins`.
- Pitfalls to document: separate scheduler instances do not coordinate, so give them disjoint nodes. All profiles in one scheduler must share the same queue-sort plugin. Use `KubeSchedulerConfiguration` v1, because older versions were removed.
- References: [Configure multiple schedulers](https://kubernetes.io/docs/tasks/extend-kubernetes/configure-multiple-schedulers/), [Scheduling framework](https://kubernetes.io/docs/concepts/scheduling-eviction/scheduling-framework/), [Scheduler configuration](https://kubernetes.io/docs/reference/scheduling/config/), [scheduler-plugins](https://github.com/kubernetes-sigs/scheduler-plugins), [kube-scheduler-simulator](https://github.com/kubernetes-sigs/kube-scheduler-simulator) (try a config without a cluster)

**GPU sharing with HAMi (vGPU)** (Advanced, needs a GPU)

- Concept: by default a Pod gets a whole GPU or none. HAMi adds a scheduler extension and a device plugin so that several Pods share one GPU: a Pod asks for `nvidia.com/gpu` (the number of virtual GPUs) plus `nvidia.com/gpumem` (device memory) and `nvidia.com/gpucores` (a share of compute). For NVIDIA devices the memory limit is enforced by intercepting CUDA calls in the container, so a Pod cannot allocate more than it was given. It is the same idea as the custom scheduler above, applied to a scarce device.
- Hardware: this lab needs a host with an NVIDIA GPU, the driver and the container toolkit. The Kubewekend VMs have none. Write that first, and decide whether the article is a guide for readers with a GPU or a walkthrough with captured output.
- Challenge: run two Pods that each ask for a slice of one GPU and show with `nvidia-smi` (inside each Pod) that each sees only its slice. Then ask for more memory than the GPU has left and read the scheduler event. Compare with the NVIDIA GPU Operator options (time slicing and MIG), and with Dynamic Resource Allocation, the Kubernetes-native direction.
- Pitfalls to document: one source says to disable the NVIDIA device plugin that the GPU Operator installs on nodes managed by HAMi, and that `gpucores` is a ceiling, not a guaranteed share. Both come from search results: confirm them in the HAMi docs.
- References: [HAMi](https://project-hami.io/), [HAMi on GitHub](https://github.com/Project-HAMi/HAMi), [Using HAMi with Kueue](https://kueue.sigs.k8s.io/docs/tasks/run/using_hami/), [CNCF: does Kubernetes DRA replace HAMi?](https://www.cncf.io/blog/2026/08/07/does-kubernetes-dra-replace-hami/), [NVIDIA GPU Operator: GPU sharing](https://docs.nvidia.com/datacenter/cloud-native/gpu-operator/latest/gpu-sharing.html), [NVIDIA GPU Operator: MIG](https://docs.nvidia.com/datacenter/cloud-native/gpu-operator/latest/gpu-operator-mig.html), [Dynamic Resource Allocation](https://kubernetes.io/docs/concepts/scheduling-eviction/dynamic-resource-allocation/)

**MLOps with MLflow and Kubeflow** (Advanced)

- Concept: two tools, two jobs. MLflow records what happened (experiments, parameters, metrics, model versions in a registry). Kubeflow runs it (Pipelines for multi-step workflows, Trainer for distributed training jobs, Katib for hyperparameter tuning, KServe for serving a model behind an endpoint). The stack already holds what MLflow needs: PostgreSQL (CloudNativePG) as the backend store and S3 (Garage or SeaweedFS) as the artifact store.
- Scope: do not install the whole Kubeflow platform. It brings its own Istio, authentication and many CRDs, and it is heavy for the Kubewekend VMs. Install only the components the lab uses (for example Pipelines and KServe, or Katib standalone). The guides I found say Kubernetes 1.31 or later, so check it against the cluster version of the repo.
- Challenge: train a small model from a Pipeline, log the run to MLflow (parameters, metrics and the model file in the object store), register the model, and serve the registered version through KServe. Then train a second version, promote it, and roll the endpoint to it. Stretch: run a Katib experiment and read its best trial from MLflow, then scale the endpoint to zero with the KEDA lab.
- Decision before writing: MLflow and Kubeflow overlap (Kubeflow has its own model registry). Decide which one is the source of truth for models and say so in the article.
- Check first: I did not find a maintained official MLflow chart. Read the MLflow docs for the current way to run the tracking server on Kubernetes, and pin every version.
- References: [Kubeflow docs](https://www.kubeflow.org/docs/), [Kubeflow Pipelines](https://www.kubeflow.org/docs/components/pipelines/), [Kubeflow Trainer](https://www.kubeflow.org/docs/components/trainer/), [Katib](https://www.kubeflow.org/docs/components/katib/), [Kubeflow manifests](https://github.com/kubeflow/manifests), [KServe](https://kserve.github.io/website/), [MLflow docs](https://mlflow.org/docs/latest/), [MLflow tracking](https://mlflow.org/docs/latest/ml/tracking/), [MLflow model registry](https://mlflow.org/docs/latest/ml/model-registry/)

**AI agents with kagent** (Intermediate)

- Concept: kagent is a CNCF Sandbox framework that runs AI agents in the cluster. Agents, the model they use and their tools are Kubernetes resources, so they go through `kubectl` and GitOps like any other manifest. Tools come from MCP (Model Context Protocol) servers, and kagent ships ones for Kubernetes, Prometheus, Grafana, Argo, Helm and others.
- Challenge: give an agent read-only access (a `Role` with `get`, `list` and `watch`, nothing else), ask it why a broken Pod is failing, and compare its answer with `kubectl describe`. Then connect it to the Prometheus of the monitoring stack and ask it about the broken app of the Alerting lab. Finish by trying to make it delete something, and show that RBAC, not the prompt, is what stops it.
- Decisions before writing: an LLM provider (a hosted API key, or a local model through Ollama, which keeps data in the cluster), and what the agent may see. Thoughtworks advises care with Sandbox-level projects that give an LLM operational powers. Say that in the article and keep the lab read-only.
- Check first: I did not confirm the exact resource names or the current version. Read the quick start and pin a version.
- References: [kagent](https://kagent.dev/), [kagent on GitHub](https://github.com/kagent-dev/kagent), [CNCF project page](https://www.cncf.io/projects/kagent/), [Thoughtworks Technology Radar](https://www.thoughtworks.com/en-ca/radar/languages-and-frameworks/kagent), [Model Context Protocol](https://modelcontextprotocol.io/)

**A local LLM on the cluster** (Intermediate)

- Concept: run a small model inside the cluster (Ollama), so an agent can use it with no API key and no data leaving the cluster. Without a GPU it is slow, but it works for a lab.
- Challenge: a Deployment with a PVC for the models, pull a small model, and call its API from another Pod. Then point the kagent lab at it. Write down the memory the model needed, and what happens when the limit is too low.
- Pitfalls to document: the model must fit in the PVC and in the memory limit. The first pull is slow. The API has no authentication, so restrict who can reach it (a NetworkPolicy).
- Stretch: compare with vLLM, which is built for GPU serving. Check what it supports on CPU before promising a lab.
- Keywords: Ollama, model pull, quantization, context size, OpenAI-compatible API, vLLM.
- References: [Ollama](https://ollama.com/), [vLLM](https://github.com/vllm-project/vllm)

### Reliability and troubleshooting

Finding out why it broke, and proving that it survives.

**Troubleshooting lab** (Starter)

- Concept: most incidents come from a short list of causes. A reader who has met each one once finds the next in minutes.
- Challenge: a script applies ten broken manifests: `ImagePullBackOff`, `CrashLoopBackOff`, `OOMKilled`, a Pod stuck in `Pending` (impossible request), a Service with no endpoints (a typo in the selector), a failing readiness probe, a missing ConfigMap, a bad Ingress host, a full quota, a node taint with no toleration. The reader fixes each with `kubectl get`, `describe`, `logs`, events and `kubectl debug`. Put the answers in a separate file.
- Keywords: `kubectl debug`, ephemeral container, events, exit codes (137, 143), probes, `Pending` reasons.
- References: [Debug Pods](https://kubernetes.io/docs/tasks/debug/debug-application/debug-pods/), [Debug running Pods](https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/), [Determine the reason for Pod failure](https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/), [Ephemeral containers](https://kubernetes.io/docs/concepts/workloads/pods/ephemeral-containers/), [kubectl debug](https://kubernetes.io/docs/reference/kubectl/generated/kubectl_debug/)

**Resource management** (Intermediate)

- Concept: the scheduler places Pods by their requests, but limits are enforced at run time: CPU is throttled, memory is killed. The QoS class (`Guaranteed`, `Burstable`, `BestEffort`) decides who is evicted first. `LimitRange` sets defaults, `ResourceQuota` caps a namespace, and a PodDisruptionBudget limits voluntary disruptions.
- Challenge: a Pod that goes over its memory limit (`OOMKilled`) and a Pod whose CPU limit is too low (see the throttling in Prometheus). Fill a node and see which Pods are evicted first. Hit a quota and read the error. Drain a node that holds a Pod protected by a PodDisruptionBudget. Stretch: run the Vertical Pod Autoscaler in recommendation mode.
- Keywords: requests against limits, CFS throttling, OOM killer, QoS class, eviction, `LimitRange`, `ResourceQuota`, PodDisruptionBudget, topology spread.
- References: [Resource management for containers](https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/), [Pod QoS classes](https://kubernetes.io/docs/concepts/workloads/pods/pod-qos/), [Resource quotas](https://kubernetes.io/docs/concepts/policy/resource-quotas/), [Limit ranges](https://kubernetes.io/docs/concepts/policy/limit-range/), [Disruptions](https://kubernetes.io/docs/concepts/workloads/pods/disruptions/), [Topology spread constraints](https://kubernetes.io/docs/concepts/scheduling-eviction/topology-spread-constraints/), [Vertical Pod Autoscaler](https://github.com/kubernetes/autoscaler/tree/master/vertical-pod-autoscaler)

**Chaos engineering** (Advanced)

- Concept: break things on purpose, with a hypothesis written first ("with one replica gone, the error rate stays under 1%"), and check that the alerts, retries and disruption budgets do what you believed.
- Challenge: kill a Pod, add network latency, and fill a disk with Chaos Mesh. Watch the burn-rate alert of the Alerting lab. If the hypothesis was wrong, fix the cause and run it again.
- Keywords: steady state, hypothesis, blast radius, `PodChaos`, `NetworkChaos`, game day.
- References: [Chaos Mesh](https://chaos-mesh.org/docs/), [LitmusChaos](https://docs.litmuschaos.io/)

**Cost visibility with OpenCost** (Starter)

- Concept: OpenCost divides the cost of the cluster between namespaces and workloads, using requests, usage and a price list. On Kind there is no cloud bill, so you give it custom prices. The lesson is how the model works.
- Challenge: set a custom price, run two namespaces, read the cost per namespace through the API, and find the over-provisioned workload by comparing requests with real usage. It reads from the Prometheus of the monitoring stack.
- Keywords: allocation, idle cost, requests against usage, right-sizing, custom pricing.
- References: [OpenCost](https://www.opencost.io/docs/)

### Extending Kubernetes

How the API grows, and what an operator really is.

**CRD validation with CEL** (Intermediate)

- Concept: a custom resource can validate itself with CEL rules in its schema, with no webhook. It is the same language as the ValidatingAdmissionPolicy example, applied to your own API.
- Challenge: write a small CRD, then add rules: a field that cannot change after creation, a replica count that cannot pass a maximum, and a rule across two fields, each with a clear message. Compare with the same rules as a ValidatingAdmissionPolicy.
- Keywords: `x-kubernetes-validations`, `self`, `oldSelf`, immutable field, transition rule, cost limits.
- References: [Custom resource definitions](https://kubernetes.io/docs/tasks/extend-kubernetes/custom-resources/custom-resource-definitions/), [CEL in Kubernetes](https://kubernetes.io/docs/reference/using-api/cel/)

**Write a small operator** (Advanced)

- Concept: an operator is a controller that watches a resource and works until the real state matches it. The core of it is the reconcile loop, owner references (cleanup by garbage collection), finalizers (cleanup of things outside the cluster) and status conditions.
- Challenge: with kubebuilder, build a `Website` resource that creates a Deployment and a Service. Delete it and watch the garbage collection. Add a finalizer that cleans an external resource, then break it and see a deletion hang, the way the COSI example hung. Stretch: add a CEL rule from the previous lab.
- Keywords: reconcile, idempotent, `ownerReferences`, finalizer, status conditions, `controller-runtime`, envtest.
- References: [The Kubebuilder Book](https://book.kubebuilder.io/), [Custom resource definitions](https://kubernetes.io/docs/tasks/extend-kubernetes/custom-resources/custom-resource-definitions/)

**Developer inner loop** (Intermediate)

- Concept: the time between saving a change and seeing it running in the cluster. Skaffold and Tilt rebuild and redeploy on save. Telepresence runs your code on your machine while the cluster thinks it is a Pod.
- Challenge: take the same small app through all three, time the loop of each, and write down when each one is the right choice.
- Keywords: file sync, live update, hot reload, intercept, port forward.
- References: [Skaffold](https://skaffold.dev/docs/), [Tilt](https://tilt.dev/), [Telepresence](https://www.telepresence.io/docs/)

## Considered and skipped

Ideas that were weighed and left out for now. The keywords and references stay here, so you can come back to them when you look for something to practise.

**Backstage (developer portal)**

- Why skipped: a large Node.js application to build and maintain. The value is in the software catalog and the templates, not in Kubernetes. Reconsider after the Crossplane lab, which gives it something to publish.
- Keywords: software catalog, scaffolder templates, TechDocs, Kubernetes plugin, `catalog-info.yaml`.
- References: [Backstage](https://backstage.io/docs/)

**Multi-cluster (Cilium Cluster Mesh, Karmada, Liqo)**

- Why skipped: every option needs two or more clusters, and the Argo CD agent lab already covers the simplest case of one hub and one spoke. Reconsider after that lab.
- Keywords: Cluster Mesh, global service, federation, propagation policy, virtual node, peering.
- References: [Karmada](https://karmada.io/docs/), [Liqo](https://liqo.io/), [Liqo on GitHub](https://github.com/liqotech/liqo), [Cilium](https://cilium.io/)

**Rook-Ceph**

- Why skipped: it wants at least three nodes and raw disks, which is heavy for Kind and for the VirtualBox VMs. Longhorn and the object-storage article already cover block and object storage.
- Keywords: Ceph, RBD, CephFS, RGW, OSD, monitor quorum.
- References: [Rook](https://rook.io/docs/rook/latest/)

**Node autoscaling (Karpenter, Cluster Autoscaler)**

- Why skipped: it needs a cloud provider to add nodes, and Kind cannot do that. Some tools can simulate nodes, but I did not check which, so look before promising a lab.
- Keywords: provisioner, `NodePool`, consolidation, scale-up, scale-down, node simulation.
- References: [Karpenter](https://karpenter.sh/docs/)

**Messaging (Strimzi for Kafka, NATS with NACK)**

- Why skipped: a decision already taken. The PostgreSQL example shows a queue with pgmq, and that covers the need without a second operator.
- Keywords: Kafka, `Kafka` and `KafkaTopic` resources, JetStream, `Stream` and `Consumer` resources, NACK.
- References: [Strimzi](https://strimzi.io/docs/operators/latest/overview), [NACK (NATS controllers for Kubernetes)](https://github.com/nats-io/nack), [NATS docs](https://docs.nats.io/)
