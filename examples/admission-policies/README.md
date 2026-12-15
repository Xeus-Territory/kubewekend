# Admission policies: webhooks, Kyverno and ValidatingAdmissionPolicy

A policy engine answers one question before an object is stored: *should this be allowed?* This example shows how the answer is produced, from the old way (an admission **webhook**, which Kyverno is built on) to the new way built into Kubernetes (**ValidatingAdmissionPolicy**, VAP). You write the same four popular rules twice, try them on the same Pods, and see where the two differ.

Suggested time: 40 minutes. It was run end to end on Kind (Kubernetes v1.36.4) with Kyverno chart 3.7.1 (installed by the `security` tag). VAP needs nothing installed.

**Table of Content**
- [Admission policies: webhooks, Kyverno and ValidatingAdmissionPolicy](#admission-policies-webhooks-kyverno-and-validatingadmissionpolicy)
  - [How a request is judged](#how-a-request-is-judged)
    - [The old way: admission webhooks](#the-old-way-admission-webhooks)
    - [Kyverno: a webhook server you do not have to write](#kyverno-a-webhook-server-you-do-not-have-to-write)
    - [The new way: ValidatingAdmissionPolicy](#the-new-way-validatingadmissionpolicy)
  - [What is in this folder](#what-is-in-this-folder)
  - [Before you start](#before-you-start)
  - [Part 1: ValidatingAdmissionPolicy](#part-1-validatingadmissionpolicy)
  - [Part 2: the same rules in Kyverno](#part-2-the-same-rules-in-kyverno)
  - [Part 3: what only Kyverno does](#part-3-what-only-kyverno-does)
    - [Mutate](#mutate)
    - [Generate](#generate)
    - [The same idea in CEL: `ValidatingPolicy`](#the-same-idea-in-cel-validatingpolicy)
  - [Part 4: when the policy engine is down](#part-4-when-the-policy-engine-is-down)
  - [Which one to use](#which-one-to-use)
  - [Clean up](#clean-up)
  - [Troubleshooting](#troubleshooting)
  - [Learn more](#learn-more)

## How a request is judged

Every write to the API server (`kubectl apply`, a controller creating a Pod) goes through a chain before it reaches etcd:

```text
request -> authentication -> authorization -> mutating admission -> schema validation -> validating admission -> etcd
```

Admission is the last gate. **Mutating** steps may change the object (add a sidecar, a default). **Validating** steps can only accept or reject it. Both exist as built-in plugins, and you can add your own.

### The old way: admission webhooks

Before 1.30 the only way to add your own rule was a **webhook**. You register a `ValidatingWebhookConfiguration`, and for each matching request the API server sends an HTTPS call to a server that you run in the cluster. That server answers allow or deny.

This works, but it moves a piece of your cluster's write path into a Pod:

- the server must be running, or writes fail (that is what `failurePolicy: Fail` means)
- every matching request waits for a network call (the default timeout is 10 seconds)
- someone has to write the server, in Go for most people, and ship, patch and scale it

### Kyverno: a webhook server you do not have to write

**Kyverno** is a ready-made webhook server. You install it, and you write rules as Kubernetes YAML (`ClusterPolicy`). Kyverno keeps its own webhook registration in step with the policies you apply. When you apply a `ClusterPolicy` it adds the webhooks it needs: on a fresh install the resource webhook configuration had no webhooks at all, and after the first policy it had one.

That also explains why Kyverno is more than a validator. Because it sits in the webhook, it can **mutate** (change the request), **generate** (create other resources) and run **background** scans and reports. Open Policy Agent Gatekeeper is the other well-known engine of this kind, and it uses the Rego language.

### The new way: ValidatingAdmissionPolicy

Kubernetes 1.30 made **ValidatingAdmissionPolicy** (VAP) generally available. The rule is written in **CEL**, a small expression language, and it is evaluated **inside the API server**. There is no server to run, no network call and no webhook to be down:

| Resource | What it holds |
|----------|---------------|
| `ValidatingAdmissionPolicy` | The rule: which resources, which CEL expressions, which message |
| `ValidatingAdmissionPolicyBinding` | Where the policy applies (namespaces, labels), and what to do when it fails: `Deny`, `Warn` or `Audit` |
| a parameter (optional) | A ConfigMap or a custom resource whose values the CEL expression reads |

The same direction continues for mutation: on the Kubernetes 1.36 cluster of this lab `MutatingAdmissionPolicy` is served as `admissionregistration.k8s.io/v1` (the comments in `master.yaml` say it is integrated from 1.36). Kyverno also moved toward CEL: chart 3.7.1 installs `ValidatingPolicy`, `MutatingPolicy`, `GeneratingPolicy`, `ImageValidatingPolicy` and `DeletingPolicy` next to the classic `ClusterPolicy`, and you try a `ValidatingPolicy` in Part 3.

## What is in this folder

| Path | What it is |
|------|------------|
| `manifests/namespaces.yaml` | Two namespaces: `vap-demo` and `kyverno-demo`. Each engine only judges its own namespace, so the two never interfere |
| `manifests/vap/` | The four rules as ValidatingAdmissionPolicy + binding |
| `manifests/kyverno/` | The same four rules as Kyverno `ClusterPolicy`, plus mutate, generate and a CEL `ValidatingPolicy` |
| `manifests/pods/` | One good Pod, five bad Pods (each breaks exactly one rule) and one Deployment |

The four rules:

| Rule | Denies |
|------|--------|
| `disallow-latest-tag` | An image without a tag, or with `:latest` |
| `require-limits` | A container without CPU and memory limits (shown as a warning, not a denial) |
| `disallow-privileged` | `securityContext.privileged: true` |
| `require-label` | A Pod without the label `team` |

Run the commands from this folder.

## Before you start

VAP is in Kubernetes itself, so Part 1 works on any cluster of 1.30 or newer. For Kyverno, enable the policy engine in `ansible/inventories/host_vars/master.yaml`:

```yaml
utilities:
  security:
    enable: true
    policy:
      enable: true
      type: "kyverno"      # opa-gatekeeper | kyverno
```

```bash
./scripts/setup.sh <distribution> utils security      # <distribution> is kind, k3s or rke2
kubectl get pods -n kyverno
kubectl apply -f manifests/namespaces.yaml
```

## Part 1: ValidatingAdmissionPolicy

Apply the four policies. Each file has the policy and its binding:

```bash
kubectl apply -f manifests/vap/
kubectl get validatingadmissionpolicy,validatingadmissionpolicybinding
```

Look at one of them. The rule `disallow-latest-tag` has two CEL expressions, each with its own message:

```yaml
spec:
  failurePolicy: Fail
  matchConstraints:
    resourceRules:
      - apiGroups: [""]
        apiVersions: ["v1"]
        operations: ["CREATE", "UPDATE"]
        resources: ["pods"]
  variables:
    - name: allContainers
      expression: "object.spec.containers + (has(object.spec.initContainers) ? object.spec.initContainers : [])"
  validations:
    - expression: "variables.allContainers.all(c, c.image.contains('@') || c.image.matches('^.+:[^:/]+$'))"
      message: "Every image needs an explicit tag (or a digest)."
    - expression: "variables.allContainers.all(c, !c.image.endsWith(':latest'))"
      messageExpression: "'The image ' + variables.allContainers.filter(c, c.image.endsWith(':latest'))[0].image + ' uses the latest tag. Pin a version.'"
```

`object` is the Pod that is being created. `variables` give a name to a piece you use twice. `message` is a fixed text, and `messageExpression` builds one from the request. The binding says where it applies and what to do:

```yaml
spec:
  policyName: disallow-latest-tag
  validationActions: ["Deny"]
  matchResources:
    namespaceSelector:
      matchLabels:
        kubernetes.io/metadata.name: vap-demo
```

Now try the Pods. The `-n` flag matters: the same files are used for both engines.

```bash
kubectl apply -n vap-demo -f manifests/pods/good.yaml
kubectl apply -n vap-demo -f manifests/pods/bad-latest.yaml
kubectl apply -n vap-demo -f manifests/pods/bad-notag.yaml
kubectl apply -n vap-demo -f manifests/pods/bad-privileged.yaml
kubectl apply -n vap-demo -f manifests/pods/no-label.yaml
kubectl apply -n vap-demo -f manifests/pods/no-limits.yaml
```

```text
pod/good created

The pods "bad-latest" is invalid: : ValidatingAdmissionPolicy 'disallow-latest-tag' with binding 'disallow-latest-tag' denied request: The image nginx:latest uses the latest tag. Pin a version.

The pods "bad-notag" is invalid: : ValidatingAdmissionPolicy 'disallow-latest-tag' with binding 'disallow-latest-tag' denied request: Every image needs an explicit tag (or a digest).

The pods "bad-privileged" is invalid: : ValidatingAdmissionPolicy 'disallow-privileged' with binding 'disallow-privileged' denied request: Privileged containers are not allowed.

The pods "no-label" is invalid: : ValidatingAdmissionPolicy 'require-label' with binding 'require-label' denied request: The Pod needs the label team

Warning: Validation failed for ValidatingAdmissionPolicy 'require-limits' with binding 'require-limits': Every container needs a CPU and a memory limit.
pod/no-limits created
```

Four things to notice:

- **`Deny` versus `Warn`.** `require-limits` is bound with `validationActions: ["Warn", "Audit"]`, so the Pod is created and the user sees a warning. This is how you introduce a rule into a cluster that already has workloads: warn first, deny later. `Audit` records the violation as an annotation in the API server audit log, which only exists if audit logging is turned on for the API server (this lab did not turn it on, so only the warning was tested).
- **A parameter.** `require-label` does not hard-code the label. It reads `params.data.label` from the ConfigMap `required-label`, which the binding points to. Change `label: team` to another key and the same policy requires that key, with no change to the policy.
- **A Deployment is not stopped at the Deployment.** The policy matches `pods`, so `kubectl apply -n vap-demo -f manifests/pods/deployment-latest.yaml` succeeds, and the Deployment then sits at `0/1`. The rejection happens later, when the ReplicaSet tries to create the Pod, and you only see it in the events:

  ```bash
  kubectl get events -n vap-demo --field-selector reason=FailedCreate
  ```

  ```text
  Warning  FailedCreate  replicaset/deploy-latest-74c988bd96  Error creating: pods "deploy-latest-74c988bd96-9q94p" is forbidden: ValidatingAdmissionPolicy 'disallow-latest-tag' with binding 'disallow-latest-tag' denied request: The image nginx:latest uses the latest tag. Pin a version.
  ```

  To reject at the Deployment as well, add a `deployments` rule with its own expression, which reads `object.spec.template.spec.containers`.

> [!NOTE]
>
> `kubectl get validatingadmissionpolicy require-limits -o yaml` shows type-checking warnings such as `undefined field 'limits'` under `status.typeChecking`. They are only warnings: the type checker does not follow the `Quantity` maps of the Pod schema. The rule works, as the `no-limits` and `good` Pods above show.

## Part 2: the same rules in Kyverno

```bash
kubectl apply -f manifests/kyverno/disallow-latest-tag.yaml \
              -f manifests/kyverno/require-limits.yaml \
              -f manifests/kyverno/disallow-privileged.yaml \
              -f manifests/kyverno/require-label.yaml
kubectl get clusterpolicy
```

```text
NAME                  ADMISSION   BACKGROUND   READY   AGE   MESSAGE
disallow-latest-tag   true        true         True    15s   Ready
disallow-privileged   true        true         True    15s   Ready
require-label         true        true         True    15s   Ready
require-limits        true        true         True    15s   Ready
```

A Kyverno rule is a **pattern**: you write the shape that a good object has. One object holds the rule, the scope and the action, with no binding:

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: disallow-privileged
spec:
  background: true
  rules:
    - name: no-privileged
      match:
        any:
          - resources:
              kinds: ["Pod"]
              namespaces: ["kyverno-demo"]
      validate:
        failureAction: Enforce            # Enforce = deny, Audit = allow and report
        message: "Privileged containers are not allowed."
        pattern:
          spec:
            containers:
              - =(securityContext):       # "=(x)": if x exists, it must match
                  =(privileged): "false"
```

The same Pods, in the other namespace:

```bash
kubectl apply -n kyverno-demo -f manifests/pods/good.yaml
kubectl apply -n kyverno-demo -f manifests/pods/bad-latest.yaml
kubectl apply -n kyverno-demo -f manifests/pods/no-limits.yaml
kubectl apply -n kyverno-demo -f manifests/pods/deployment-latest.yaml
```

```text
pod/good created

Error from server: error when creating "manifests/pods/bad-latest.yaml": admission webhook "validate.kyverno.svc-fail" denied the request:

resource Pod/kyverno-demo/bad-latest was blocked due to the following policies

disallow-latest-tag:
  validate-image-tag: 'validation error: The latest tag is not allowed. Pin a version.
    rule validate-image-tag failed at path /spec/containers/0/image/'

pod/no-limits created

Error from server: error when creating "manifests/pods/deployment-latest.yaml": admission webhook "validate.kyverno.svc-fail" denied the request:

resource Deployment/kyverno-demo/deploy-latest was blocked due to the following policies

disallow-latest-tag:
  autogen-validate-image-tag: 'validation error: The latest tag is not allowed. Pin
    a version. rule autogen-validate-image-tag failed at path /spec/template/spec/containers/0/image/'
```

The other bad Pods (`bad-notag`, `bad-privileged`, `no-label`) were blocked the same way, each by its own policy. Compare with Part 1:

- **The webhook name is in the message** (`validate.kyverno.svc-fail`): the call went to Kyverno, not to the API server's own code.
- **The Deployment is blocked at once.** Kyverno writes extra rules for Pod controllers by itself (`autogen-...`), so one rule on `Pod` also covers Deployments, StatefulSets, Jobs and the like. With VAP you write that rule yourself.
- **`Audit` leaves a report.** `no-limits` was created, and Kyverno recorded the failure in a PolicyReport after a short delay:

  ```bash
  kubectl get policyreport -n kyverno-demo
  ```

  ```text
  NAME                                   KIND   NAME        PASS   FAIL   WARN   ERROR   SKIP   AGE
  4872925b-f874-43b8-bdda-6dc6c07207f7   Pod    good        5      0      0      0       0      2s
  b7079b1e-4b8e-4958-a3a2-95301683b1b6   Pod    no-limits   4      1      0      0       0      1s
  ```

  A VAP `Audit` goes to the audit log, which you have to enable and read yourself. Kyverno's report is a Kubernetes resource that you can query, and `background: true` also scans the objects that already exist.

## Part 3: what only Kyverno does

VAP can say yes or no. Kyverno can also change the request and create resources.

### Mutate

`extra-mutate.yaml` adds a label and turns off the service account token, only when the Pod did not set them. `+(name)` is the "add if missing" anchor:

```bash
kubectl apply -f manifests/kyverno/extra-mutate.yaml
kubectl delete pod good -n kyverno-demo
kubectl apply -n kyverno-demo -f manifests/pods/good.yaml
kubectl get pod good -n kyverno-demo -o jsonpath='{.metadata.labels}{"\n"}{.spec.automountServiceAccountToken}{"\n"}'
```

```text
{"managed-by":"kyverno","team":"web"}
false
```

The manifest has `team: web` only. Kyverno added the rest. Mutation also runs **before** validation, so a validating policy sees the changed object.

### Generate

`extra-generate.yaml` creates a ResourceQuota in every new namespace that carries the label `kubewekend/baseline=true`. `synchronize: true` keeps it in place:

```bash
kubectl apply -f manifests/kyverno/extra-generate.yaml
kubectl create namespace team-a
kubectl label namespace team-a kubewekend/baseline=true
kubectl get resourcequota -n team-a
```

```text
NAME       REQUEST                                                 LIMIT   AGE
baseline   pods: 0/10, requests.cpu: 0/2, requests.memory: 0/2Gi           10s
```

Delete the quota by hand (`kubectl delete resourcequota baseline -n team-a`) and Kyverno created it again within about 12 seconds. Remove the namespace when you are done: `kubectl delete namespace team-a`.

### The same idea in CEL: `ValidatingPolicy`

Kyverno's newer API is the same CEL you used in Part 1, with Kyverno's features around it. Replace the classic policy of the same rule with it:

```bash
kubectl delete clusterpolicy disallow-latest-tag
kubectl apply -f manifests/kyverno/validatingpolicy-latest-tag.yaml
kubectl get validatingpolicy
kubectl apply -n kyverno-demo -f manifests/pods/bad-latest.yaml
```

```text
NAME                      AGE   READY
disallow-latest-tag-cel   15s   true

Error from server: error when creating "manifests/pods/bad-latest.yaml": admission webhook "vpol.validate.kyverno.svc-fail" denied the request: Policy disallow-latest-tag-cel failed: Every image needs a pinned tag, and latest is not a pinned tag.
```

Look at the webhook name: `vpol.validate.kyverno.svc-fail`. The rule is written in CEL, but it is still evaluated **by Kyverno, through a webhook**. It is not a VAP. Only the language is shared, so a CEL rule you know from Part 1 moves between the two with little change.

## Part 4: when the policy engine is down

This is the difference that matters in production. Each engine was tested with the Kyverno admission controller (a single replica, as in the lab) stopped in two ways.

**A graceful stop** (`kubectl scale deployment kyverno-admission-controller -n kyverno --replicas=0`). Kyverno removes its own webhook configuration on the way out, so nothing was enforced (abridged output):

```text
t+5s:  validatingwebhookconfigurations ... "kyverno-resource-validating-webhook-cfg" not found
a Pod with the latest tag in kyverno-demo: pod/bad-latest-2 created
```

When Kyverno came back (about 10 seconds after the rollout), the webhook returned and `bad-latest` was denied again. A graceful stop is **fail open**.

**An ungraceful loss** (`kubectl delete pod <the controller pod> -n kyverno --grace-period=0 --force`). The webhook configuration stays, but nothing answers it, and `failurePolicy` is `Fail` (abridged: a probe every 3 seconds with `kubectl apply --dry-run=server`):

```text
t+3s   good Pod in the default namespace: Internal error occurred: failed calling webhook "mutate.kyverno.svc-fail": failed to call webhook: Post "https://kyverno-svc.kyverno.svc:443/mutat...
...
t+42s  good Pod in the default namespace: Internal error occurred: failed calling webhook "mutate.kyverno.svc-fail" ...
t+45s  good Pod in the default namespace: pod/probe-4176 created (server dry run)
```

For about 45 seconds **every** Pod creation in the cluster failed, including in `default`, where none of your policies apply, until the new controller Pod was ready. This is the cost of a webhook: a policy engine that is down blocks the write path for everyone. The usual answers are to run several replicas of the Kyverno admission controller (one was used here), to exclude system namespaces (Kyverno already excludes `kube-system` and `kyverno`), and to keep the number of webhooks small.

**VAP does not have this problem.** With Kyverno scaled to zero, the VAP in `vap-demo` still denied `bad-latest`:

```text
The pods "bad-latest" is invalid: : ValidatingAdmissionPolicy 'disallow-latest-tag' with binding 'disallow-latest-tag' denied request: The image nginx:latest uses the latest tag. Pin a version.
```

The rule runs inside the API server, so it is available whenever the API server is.

## Which one to use

| | ValidatingAdmissionPolicy | Kyverno |
|---|---------------------------|---------|
| Installs | Nothing: in Kubernetes 1.30+ | A chart (four controllers) |
| Rule language | CEL | YAML patterns, JMESPath, or CEL (`ValidatingPolicy`) |
| Runs | Inside the API server | In a webhook server (Pods in your cluster) |
| If the engine is down | Not affected | Writes can fail (`failurePolicy: Fail`) |
| Validate | Yes: `Deny`, `Warn`, `Audit` | Yes: `Enforce`, `Audit` |
| Mutate | `MutatingAdmissionPolicy` (1.36 in this lab) | Yes, with more options |
| Generate resources | No | Yes |
| Rules for Deployments, Jobs, ... | Write one for each | Generated from the Pod rule |
| Reports on existing objects | No (audit log only) | PolicyReports, with background scans |
| Reads other resources | Only parameters | Yes: ConfigMaps, API calls, external data |
| Verify image signatures | No | Yes (`verifyImages`, `ImageValidatingPolicy`) |
| Exceptions for one workload | A second binding or a `matchConditions` | `PolicyException` |

A practical split: put the **simple, always-on** checks (no `latest`, no privileged, limits, labels) in VAP, where they cost nothing and cannot go down. Use Kyverno for what VAP cannot do: mutate and generate, reports, image verification, and rules that read other objects. The two run side by side without conflict, as this example shows.

## Clean up

```bash
kubectl delete -f manifests/vap/ --ignore-not-found
kubectl delete clusterpolicy disallow-latest-tag require-limits disallow-privileged require-label add-defaults namespace-baseline --ignore-not-found
kubectl delete validatingpolicy disallow-latest-tag-cel --ignore-not-found
kubectl delete namespace vap-demo kyverno-demo team-a --ignore-not-found
```

The policies are deleted by name, so any policy of your own is left alone. The generated ResourceQuota goes with its namespace.

## Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `no matches for kind "ClusterPolicy"` | Kyverno is not installed | `./scripts/setup.sh <distribution> utils security` |
| A Pod is created although a policy should deny it | The Pod is in another namespace: the policies only match `vap-demo` and `kyverno-demo` | Use `-n` as shown, or change the `namespaces` and the `namespaceSelector` |
| A VAP does nothing | There is no binding, or its selector does not match the namespace | `kubectl get validatingadmissionpolicybinding`, and read `matchResources` |
| `require-label` is denied with a parameter error | The ConfigMap `required-label` is missing (`parameterNotFoundAction: Deny`) | Apply `vap/require-label.yaml` as a whole |
| The Deployment is created but has no Pods (VAP) | The rule matches Pods, so the rejection is at the ReplicaSet | `kubectl get events --field-selector reason=FailedCreate` |
| The generated ResourceQuota does not appear | The label was added to a namespace before the policy existed, or the label is wrong | Apply the policy first, then label (or relabel) the namespace |
| `failed calling webhook "...kyverno.svc-fail"` for any Pod | The Kyverno admission controller is not running or not ready | `kubectl get pods -n kyverno`, wait for it, or see Part 4 |

## Learn more

- [ValidatingAdmissionPolicy](https://kubernetes.io/docs/reference/access-authn-authz/validating-admission-policy/) and [MutatingAdmissionPolicy](https://kubernetes.io/docs/reference/access-authn-authz/mutating-admission-policy/)
- [Dynamic admission control (webhooks)](https://kubernetes.io/docs/reference/access-authn-authz/extensible-admission-controllers/)
- [Kyverno documentation](https://kyverno.io/docs/) and its [policy library](https://kyverno.io/policies/)
- [CEL in Kubernetes](https://kubernetes.io/docs/reference/using-api/cel/)
- [Kubewekend Session Extra 5 - Learn about the security model in Kubernetes](https://wiki.xeusnguyen.xyz/Tech-Second-Brain/Personal/Kubewekend/Kubewekend-Session-Extra-5)
