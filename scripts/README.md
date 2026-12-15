# Kubewekend CLI

> Unified Bash CLI to setup and operate **Kind** / **K3s** / **RKE2** Kubernetes clusters for workshops, demos, and local experiments.

---

## Table of Contents

- [Kubewekend CLI](#kubewekend-cli)
  - [Table of Contents](#table-of-contents)
  - [Prerequisites](#prerequisites)
  - [Getting Started](#getting-started)
  - [CLI Reference](#cli-reference)
    - [env — Environment Management](#env--environment-management)
    - [vagrant — VM Lifecycle](#vagrant--vm-lifecycle)
    - [inventory — Ansible Inventory](#inventory--ansible-inventory)
    - [kind — Kind Cluster Operations](#kind--kind-cluster-operations)
    - [k3s — K3s Cluster Operations](#k3s--k3s-cluster-operations)
    - [rke2 — RKE2 Cluster Operations](#rke2--rke2-cluster-operations)
    - [network — VirtualBox NAT Network](#network--virtualbox-nat-network)
    - [config — Cluster Configuration](#config--cluster-configuration)
    - [versions — Pinned Versions](#versions--pinned-versions)
    - [quickstart — Guided Workflows](#quickstart--guided-workflows)
    - [doctor — Check Before You Set Up](#doctor--check-before-you-set-up)
    - [plan — See What a Setup Would Do](#plan--see-what-a-setup-would-do)
    - [completion — Shell Completion](#completion--shell-completion)
  - [Global Options (kind / k3s / rke2)](#global-options-kind--k3s--rke2)
  - [Workflow Examples](#workflow-examples)
    - [1. Kind on Vagrant (VirtualBox)](#1-kind-on-vagrant-virtualbox)
    - [2. K3s Standalone on Vagrant](#2-k3s-standalone-on-vagrant)
    - [3. K3s on Remote VPS](#3-k3s-on-remote-vps)
    - [4. K3s High-Availability (HA)](#4-k3s-high-availability-ha)
    - [5. Kind on Localhost (No Vagrant)](#5-kind-on-localhost-no-vagrant)
    - [6. LGTM Observability Stack + Testing Application](#6-lgtm-observability-stack--testing-application)
    - [7. RKE2 Standalone on Vagrant / Remote VPS](#7-rke2-standalone-on-vagrant--remote-vps)
    - [8. RKE2 High-Availability (HA)](#8-rke2-high-availability-ha)
  - [Available Setup Options](#available-setup-options)
  - [Available Utility Tags](#available-utility-tags)
  - [Project Structure](#project-structure)
  - [Configuration Files](#configuration-files)
  - [Contributing](#contributing)
    - [Code layout](#code-layout)
    - [Debugging](#debugging)
    - [Checks before you commit](#checks-before-you-commit)

---

## Prerequisites

| Tool | Required | Purpose |
|------|----------|---------|
| [vagrant](https://developer.hashicorp.com/vagrant/docs/installation) | Yes* | VM provisioning |
| [VirtualBox](https://www.virtualbox.org/wiki/Downloads) | Yes* | VM provider |
| [ansible](https://docs.ansible.com/ansible/latest/installation_guide/intro_installation.html) | Yes | Cluster orchestration |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | Yes | Kubernetes CLI |
| [helm](https://helm.sh/docs/intro/install/) | Yes | Helm chart management |
| [docker](https://docs.docker.com/engine/install/) | Optional | Required for Kind clusters |
| [kind](https://kind.sigs.k8s.io/docs/user/quick-start#installation) | Optional | Kind cluster binary (installed by playbook) |
| [jq](https://jqlang.github.io/jq/download/) | Optional | JSON processing |

> \* Vagrant + VirtualBox are only required for local VM workflows. For remote VPS, only ansible + SSH are needed.

Verify with:

```bash
./scripts/setup.sh env check
```

---

## Getting Started

```bash
# 1. Make the script executable
chmod +x ./scripts/setup.sh

# 2. Initialize .env from template
./scripts/setup.sh env init
# Edit .env with your SSH_USER and SSH_KEY

# 3. Check the tools, the configuration and the inventory, then see what a setup would do
./scripts/setup.sh env check
./scripts/setup.sh doctor
./scripts/setup.sh plan kind

# 4. Follow a quickstart guide
./scripts/setup.sh quickstart kind-vagrant
./scripts/setup.sh quickstart k3s-vagrant
./scripts/setup.sh quickstart k3s-remote
./scripts/setup.sh quickstart rke2-vagrant
./scripts/setup.sh quickstart rke2-remote
```

---

## CLI Reference

```
./scripts/setup.sh <command> [subcommand] [options]
./scripts/setup.sh help                        # global help
./scripts/setup.sh <command> help              # per-command help
```

### env — Environment Management

| Subcommand | Description |
|------------|-------------|
| `env check` | Verify all required/optional tools are installed |
| `env init` | Create `.env` from `template.env` |
| `env show` | Print current environment variables |

```bash
./scripts/setup.sh env check
./scripts/setup.sh env init
./scripts/setup.sh env show
```

### vagrant — VM Lifecycle

| Subcommand | Description |
|------------|-------------|
| `vagrant up [machines...]` | Provision VMs (default: `k8s-master-machine`) |
| `vagrant halt [machines...]` | Stop VMs |
| `vagrant destroy [machines...]` | Destroy VMs (with confirmation) |
| `vagrant status` | Show VM status |
| `vagrant ssh <machine>` | SSH into a VM |
| `vagrant reload [machines...]` | Reload VMs |
| `vagrant config [show]` | What `vagrant up` would create: settings per role, machines with their image, private IPs, SSH ports, the boxes installed on this host and the init shell. Existing VMs are neither read nor changed |
| `vagrant config edit` | Open the `Vagrantfile` in `$EDITOR`, then report a syntax error if there is one |
| `vagrant config set <master\|master-join\|worker> [--cpus N] [--memory MB] [--box NAME]` | Change one row of the `VM_SIZES` block of the `Vagrantfile`: `master` is the static control-plane (`k8s-master-machine`), `master-join` the joining masters. `--box` accepts only an installed box |

```bash
# Provision master
./scripts/setup.sh vagrant up k8s-master-machine

# Provision master + 2 workers
./scripts/setup.sh vagrant up k8s-master-machine k8s-worker-machine-1 k8s-worker-machine-2

# Provision workers by regex
./scripts/setup.sh vagrant up "/k8s-worker-machine-[1-2]/"

# SSH into master
./scripts/setup.sh vagrant ssh k8s-master-machine

# Halt all
./scripts/setup.sh vagrant halt

# VM sizing: show it, change a role, edit by hand
./scripts/setup.sh vagrant config
./scripts/setup.sh vagrant config set master --cpus 4 --memory 4096
./scripts/setup.sh vagrant config set master-join --memory 3072
./scripts/setup.sh vagrant config set worker --memory 2048
./scripts/setup.sh vagrant config set worker --box ubuntu/jammy64
./scripts/setup.sh vagrant config edit
```

**VM sizing.** CPUs and memory are kept in one block at the top of the `Vagrantfile`, one line per role:

```ruby
VM_SIZES = {
  "master"      => { cpus: 2, memory: 3072, box: "ubuntu/jammy64" }, # k8s-master-machine
  "master-join" => { cpus: 2, memory: 2048, box: "ubuntu/jammy64" }, # k8s-master-machine-1 and -2
  "worker"      => { cpus: 1, memory: 1024, box: "ubuntu/jammy64" }, # k8s-worker-machine-1 to -3
}.freeze
```

Each `set` role changes exactly its own row, so the static control-plane (`master`, where the API server the others join runs) can be
sized differently from the joining masters (`master-join`). A change applies to a new
VM on `vagrant up` and to an existing one on `vagrant reload`. Like every Vagrant command, `vagrant config` needs
`SSH_USER` and `SSH_KEY` from `.env`. The machine list is read by evaluating the `Vagrantfile` with the system `ruby`;
without `ruby` only the sizes are shown.

**Boxes (images).** Each role names its box, so you can keep using Vagrant with images you add yourself:
`vagrant box add --name NAME <file-or-url>`, then `vagrant config set <role> --box NAME`. `set` refuses a box that is not
installed on this host, so `vagrant up` never has to download one. The init shell uses `apt` and every machine logs in as
`SSH_USER`, so use a Debian or Ubuntu box with that user. A new box only applies to new VMs: an existing one has to be
destroyed (which deletes its data) and created again.

### inventory — Ansible Inventory

| Subcommand | Description |
|------------|-------------|
| `inventory generate` | Auto-generate inventory from running Vagrant VMs |
| `inventory show` | Display current inventory file |
| `inventory ping [group]` | Test SSH connectivity (defaults to `all`) |
| `inventory set-remote` | Interactive wizard to configure remote VPS inventory |

```bash
# Auto-generate from vagrant
./scripts/setup.sh inventory generate

# Test connectivity to all hosts
./scripts/setup.sh inventory ping

# Test only standalone masters
./scripts/setup.sh inventory ping standalone-masters

# Setup remote VPS inventory (interactive)
./scripts/setup.sh inventory set-remote
```

### kind — Kind Cluster Operations

| Subcommand | Description |
|------------|-------------|
| `kind setup` | Install tools + create Kind cluster + configure networking |
| `kind destroy` | Remove Kind cluster and related components |
| `kind utils <tags...>` | Install K8s utilities by [tag](#available-utility-tags) |
| `kind utils --list` | List utility tags, supported options and status from `master.yaml` |

```bash
# Full setup
./scripts/setup.sh kind setup

# Setup targeting a specific host
./scripts/setup.sh kind setup --host k8s-master-machine

# Preview without executing
./scripts/setup.sh kind setup --dry-run

# Destroy
./scripts/setup.sh kind destroy

# Install utilities
./scripts/setup.sh kind utils certmanager dashboard
./scripts/setup.sh kind utils ingress_test apigateway_test
```

### k3s — K3s Cluster Operations

| Subcommand | Description |
|------------|-------------|
| `k3s setup` | Setup standalone K3s cluster (1 master + N workers) |
| `k3s ha-setup` | Setup HA K3s cluster (3+ masters + N workers) |
| `k3s destroy` | Uninstall K3s from all inventory nodes |
| `k3s utils <tags...>` | Install K8s utilities by [tag](#available-utility-tags) |
| `k3s utils --list` | List utility tags, supported options and status from `master.yaml` |

```bash
# Standalone setup
./scripts/setup.sh k3s setup

# HA setup (requires inventory + master.yaml pre-configured)
./scripts/setup.sh k3s ha-setup

# Destroy
./scripts/setup.sh k3s destroy

# Utilities
./scripts/setup.sh k3s utils certmanager gitops dashboard
```

### rke2 — RKE2 Cluster Operations

| Subcommand | Description |
|------------|-------------|
| `rke2 setup` | Setup standalone RKE2 cluster (1 master + N workers), one node per `--host` |
| `rke2 ha-setup` | Setup HA RKE2 cluster (3+ masters + N workers) |
| `rke2 destroy` | Uninstall RKE2 from all inventory nodes |
| `rke2 utils <tags...>` | Install K8s utilities by [tag](#available-utility-tags) |
| `rke2 utils --list` | List utility tags, supported options and status from `master.yaml` |

```bash
# Standalone setup (master first, then workers)
./scripts/setup.sh rke2 setup --host k8s-master-machine
./scripts/setup.sh rke2 setup --host k8s-worker-machine-1

# HA setup (requires inventory + master.yaml pre-configured)
./scripts/setup.sh rke2 ha-setup

# Destroy
./scripts/setup.sh rke2 destroy

# Utilities
./scripts/setup.sh rke2 utils certmanager gitops dashboard
```

### network — VirtualBox NAT Network

| Subcommand | Description |
|------------|-------------|
| `network hookup [name] [cidr]` | Create NAT network and attach VMs (default: `KubewekendNet 10.0.69.0/24`) |
| `network return-nat` | Revert all VMs back to default NAT |
| `network status` | List VirtualBox NAT networks |

```bash
./scripts/setup.sh network hookup
./scripts/setup.sh network hookup MyNet 10.0.100.0/24
./scripts/setup.sh network return-nat
./scripts/setup.sh network status
```

### config — Cluster Configuration

| Subcommand | Description |
|------------|-------------|
| `config --list [target]` | List [setup options](#available-setup-options) (supported, in development, current values); `target`: `kind` \| `k3s` \| `rke2` \| `utils` (aliases: `list`, `-l`) |
| `config show` | Print `ansible/inventories/host_vars/master.yaml` |
| `config validate [--strict]` | Check `master.yaml` for keys no playbook reads (such as an `enable` switch under `highAvailability`), archived ingress / Gateway API classes and utilities enabled without a tag. Exit 1 on errors; `--strict` also fails on warnings. The setup commands print the same findings as warnings |
| `config edit` | Open `master.yaml` in `$EDITOR` |
| `config worker-show` | Print `worker.yaml` |
| `config worker-edit` | Open `worker.yaml` in `$EDITOR` |

```bash
./scripts/setup.sh config --list        # Kind, K3s and RKE2 setup options
./scripts/setup.sh config --list k3s    # one distribution
./scripts/setup.sh config --list utils  # utility tags (same as `kind utils --list`)
./scripts/setup.sh config show
./scripts/setup.sh config validate      # is master.yaml saying something the playbooks ignore?
./scripts/setup.sh config edit
```

### versions — Pinned Versions

| Subcommand | Description |
|------------|-------------|
| `versions list [filter]` | Current pinned versions (charts, tools, manifests, cluster versions) with their `file:line` locations; flags components pinned to different versions. `filter`: component name or group (`kubernetes`, `host-tools`, `networking`, `utilities`) |
| `versions bump <component> <version>` | Replace the pinned version everywhere it is used; shows a disclaimer and a preview, then asks for confirmation (`--dry-run` to preview only, `--yes` to skip the prompt) |
| `versions sync [--check]` | Validate the pins (every registry entry found, one version each) and regenerate the [Versions tables](../docs/reference/versions.md) in the root README and `docs/reference/versions.md` between the `versions:begin` / `versions:end` markers. `--check` only reports (CI). Runs as the `kubewekend-versions-sync` pre-commit hook |

> [!WARNING]
>
> Bumping is at your own risk. Kubewekend only tests the versions pinned in this repository: a newer chart or tool can change its templates, values or defaults and stop working with the Kubewekend playbooks and value templates. Read the release notes, preview with `--dry-run`, and test on a disposable cluster first.

```bash
./scripts/setup.sh versions list
./scripts/setup.sh versions list networking
./scripts/setup.sh versions bump cilium 1.20.6 --dry-run   # preview
./scripts/setup.sh versions bump k3s v1.35.8+k3s1          # updates master.yaml + worker.yaml
```

Pins are found by pattern (registry `VERSION_REGISTRY` in `scripts/lib/versions_registry.sh`), not by line number. Adding a package = one registry line (`name|group|files|anchor|extract|note`, empty `extract` for Helm charts, no `|` inside patterns). The optional `note` describes the essential configuration Kubewekend applies (plain text or code spans, no `|` or single quote); it is shown by `versions list`, the `versions bump` preview and the Notes column of the README Versions table; check it with `versions list <name>`. Not tracked: unpinned tools (kubectl, Helm, Calico, Flux CLI), (listed by hand in the root README).

**Pre-commit hook.** `.pre-commit-config.yaml` runs `versions sync` when pinned files, `README.md`, `setup.sh` or `scripts/lib/` change. If the Versions tables are stale, the hook rewrites `README.md` and the commit stops once (like `helm-docs`): review, `git add README.md`, commit again. If a pin is missing or pinned to different versions, the hook fails until it is fixed (e.g. with `versions bump`).

```bash
pre-commit install                                   # once per clone
pre-commit run kubewekend-versions-sync --all-files  # run it manually
./scripts/setup.sh versions sync --check             # CI: fail when the README is stale
```

### quickstart — Guided Workflows

| Subcommand | Description |
|------------|-------------|
| `quickstart kind-local` | Kind on localhost (no Vagrant) |
| `quickstart kind-vagrant` | Kind on Vagrant VMs |
| `quickstart k3s-vagrant` | K3s on Vagrant VMs |
| `quickstart k3s-remote` | K3s on remote VPS |
| `quickstart rke2-vagrant` | RKE2 on Vagrant VMs |
| `quickstart rke2-remote` | RKE2 on remote VPS |

```bash
./scripts/setup.sh quickstart kind-vagrant
./scripts/setup.sh quickstart k3s-remote
```

---

### doctor — Check Before You Set Up

Checks this machine, `.env`, `master.yaml` / `worker.yaml` and the inventory **before** you run a setup, and says what to
fix. It is read-only and never contacts a cluster; `--ping` additionally runs `ansible all -m ping`. The exit code is 1
when anything fails.

| Section | What it checks |
|---------|----------------|
| Tools | `ansible-playbook` and `ssh` are **required**; `ansible`, `vagrant`, `VBoxManage`, `kubectl`, `helm`, `docker`, `jq` and `yq` are only reported. The installed `ansible-core` is compared with the version pinned in `requirements.txt` |
| Environment | `.env`, and the SSH key `vagrant up` needs (only when `vagrant` is installed) |
| Configuration | `master.yaml` / `worker.yaml` exist, contain no tab, and no column-0 comment inside a block; everything `config validate` reports (keys no playbook reads, archived controllers, utilities enabled without a tag) |
| Inventory | A master exists; a standalone cluster has exactly one; for HA, `[ha_master_init]` has exactly one host and the control-plane count is odd with embedded etcd; the SSH key named in `[all:vars]` exists |
| This machine | The ports Kind forwarding would use (only when `networkForwarding` is on), whether the Docker daemon answers, and the current `kubectl` context |

Each line is `[ OK ]`, `[ -- ]` (optional, nothing to do), `[WARN]` or `[FAIL]`. Abridged output on a machine without Ansible:

```text
  ▸ TOOLS ON THIS MACHINE
  [FAIL] ansible-playbook is not installed (needed for: every setup, ha-setup, destroy and utils command). Install the pinned Ansible with: pip install -r requirements.txt
  [ OK ] ssh  /usr/bin/ssh
  [ -- ] ansible not installed (optional: inventory ping)
  ▸ CONFIGURATION (ansible/inventories/host_vars)
  [ OK ] master.yaml found
  [ OK ] master.yaml passes config validate
  ▸ INVENTORY
  [WARN] no inventory yet: ./scripts/setup.sh inventory generate (Vagrant VMs) or inventory set-remote (a VPS)

[ERROR] 1 failure(s), 2 warning(s), 12 ok: fix the [FAIL] lines first
```

```bash
./scripts/setup.sh doctor
./scripts/setup.sh doctor --ping
```

### plan — See What a Setup Would Do

Prints what the next `kind`, `k3s` or `rke2` setup would build, read from `master.yaml` and the inventory, followed by the
utilities you enabled and the exact commands to run, in order. Read-only: nothing is installed or contacted. It is the
"what will happen" view that goes with [`config --list`](#config--cluster-configuration) (what is supported) and
[`doctor`](#doctor--check-before-you-set-up) (is this machine ready). Warnings from `config validate` that apply to the
cluster are shown too.

```bash
./scripts/setup.sh plan kind
./scripts/setup.sh plan k3s        # also lists the inventory groups and one setup command per host
./scripts/setup.sh plan utils      # only the enabled utilities and the tags to install
```

```text
  ▸ KIND CLUSTER
  Node image                kindest/node:v1.36.4
  Nodes                     1 control-plane, 0 worker
  Load balancer             ON  cloud-provider-kind
  Ingress                   ON  traefik
  ...
  ▸ UTILITIES
  certmanager          ON   Install cert-manager
  ...
  OFF: monitoring, service_mesh

  ▸ COMMANDS, IN ORDER
  1. ./scripts/setup.sh doctor
  2. ./scripts/setup.sh kind setup
  3. ./scripts/setup.sh kind utils ingress_test apigateway_test certmanager dashboard storage ...
```

### completion — Shell Completion

Prints a completion script for bash or zsh. Nothing in it is hand-maintained: commands, subcommands, utility tags,
version names and ansible flags are read from the CLI itself, and `--host` completes the hosts of your inventory when you
press TAB. Because it is generated, it cannot go stale: adding a command or a utility is enough.

```bash
source <(./scripts/setup.sh completion bash)     # add to ~/.bashrc
source <(./scripts/setup.sh completion zsh)      # add to ~/.zshrc
```

For example `./scripts/setup.sh kind utils cert<TAB>` completes `certmanager`, and `versions bump cil<TAB>` completes
`cilium`. The zsh script loads the same function through zsh's `bashcompinit`. The pre-commit `completion` check fails
when the generated script misses a command, a utility tag or a flag.

## Global Options (kind / k3s / rke2)

These options are available on `kind setup/destroy/utils` `k3s setup/ha-setup/destroy/utils` and `rke2 setup/ha-setup/destroy/utils`:

| Option | Description |
|--------|-------------|
| `--host, -H <name>` | Ansible host target (default: `k8s-master-machine`) |
| `--dry-run` | Print the ansible command without executing |
| `--skip-tags <tags>` | Comma-separated ansible tags to skip |
| `--extra-vars <vars>` | Additional ansible extra-vars (`key=value`) |

```bash
# Dry run
./scripts/setup.sh kind setup --dry-run

# Target a different host
./scripts/setup.sh k3s setup --host my-vps-node

# Skip specific tasks
./scripts/setup.sh kind setup --skip-tags install_common

# Use another Kubernetes version for the Kind nodes: change kindCluster.image in master.yaml
# (no extra-var reads it; `versions bump` edits the pinned value for you)
./scripts/setup.sh versions bump kind-node v1.35.8 --dry-run
./scripts/setup.sh versions bump kind-node v1.35.8
./scripts/setup.sh kind setup
```

---

## Workflow Examples

### 1. Kind on Vagrant (VirtualBox)

```bash
# Provision VM
./scripts/setup.sh env init
./scripts/setup.sh vagrant up k8s-master-machine

# Generate inventory and verify
./scripts/setup.sh inventory generate
./scripts/setup.sh inventory ping

# Create Kind cluster
./scripts/setup.sh kind setup

# Add cert-manager + test ingress
./scripts/setup.sh kind utils certmanager ingress_test

# Teardown
./scripts/setup.sh kind destroy
./scripts/setup.sh vagrant destroy k8s-master-machine
```

### 2. K3s Standalone on Vagrant

```bash
# Provision master + worker
./scripts/setup.sh vagrant up k8s-master-machine k8s-worker-machine-1

# Generate inventory
./scripts/setup.sh inventory generate
./scripts/setup.sh inventory ping

# (Optional) Review / edit cluster config
./scripts/setup.sh config edit

# Setup K3s
./scripts/setup.sh k3s setup

# Get kubeconfig
ssh vagrant@192.168.56.99 'sudo cat /etc/rancher/k3s/k3s.yaml' > ~/.kube/config
# Replace 127.0.0.1 with 192.168.56.99 in the kubeconfig file

# Install utilities
./scripts/setup.sh k3s utils certmanager gitops ingress_test

# Teardown
./scripts/setup.sh k3s destroy
./scripts/setup.sh vagrant destroy
```

### 3. K3s on Remote VPS

```bash
# Interactive inventory wizard
./scripts/setup.sh inventory set-remote
# Enter: VPS IP, SSH port, SSH user, key path, number of workers

# Verify connectivity
./scripts/setup.sh inventory ping

# Edit cluster config (set tlsSANs, loadBalancer IP pool for your network)
./scripts/setup.sh config edit

# Setup K3s
./scripts/setup.sh k3s setup

# Get kubeconfig
ssh root@<vps-ip> 'sudo cat /etc/rancher/k3s/k3s.yaml' > ~/.kube/config
# Replace 127.0.0.1 with your VPS IP

# Install GitOps + cert-manager
./scripts/setup.sh k3s utils certmanager gitops

# Teardown
./scripts/setup.sh k3s destroy
```

### 4. K3s High-Availability (HA)

```bash
# 1. Edit inventory with HA groups
#    ansible/inventories/hosts needs:
#    [ha_master_init]    — exactly 1 bootstrap node
#    [ha_master_join]    — additional control-plane nodes
#    [ha_worker]         — agent nodes

# 2. Review the HA datastore in config (there is no enable switch or replica count:
#    the inventory groups decide how many control-plane nodes you get)
./scripts/setup.sh config edit
# Set: k3sCluster.highAvailability.dataStorage.type: etcd   # etcd | postgres

# 3. Run HA setup
./scripts/setup.sh k3s ha-setup

# 4. Teardown
./scripts/setup.sh k3s destroy
```

### 5. Kind on Localhost (No Vagrant)

> [!WARNING]
> Not recommended for your main machine. With `kindCluster.networkForwarding.enable: true`, Kind creates `socat-netforward-port-80/443`
> systemd services that route host traffic on port 80/443 into the cluster. **Remember to run `./scripts/setup.sh kind destroy`
> (or `sudo systemctl disable --now socat-netforward-port-80 socat-netforward-port-443`) when you are done**, or set
> `networkForwarding.enable: false` to skip them.

```bash
# Point the master host (same hostname) to your own machine
cat > ansible/inventories/hosts <<'EOF'
[standalone-masters]
k8s-master-machine ansible_host=127.0.0.1 ansible_connection=local

[standalone-all:children]
standalone-masters

[all:vars]
ansible_user=$USER
EOF

# Setup Kind
./scripts/setup.sh kind setup --host k8s-master-machine

# Verify
kubectl cluster-info --context kind-kubewekend

# Cleanup
./scripts/setup.sh kind destroy
```

### 6. LGTM Observability Stack + Testing Application

Deploy the full LGTM observability stack (Prometheus + Grafana + Loki + Tempo + Pyroscope) and then run the bundled demo application to exercise traces, logs, metrics, and profiling together.

```bash
# 1. Spin up a cluster (Kind example)
./scripts/setup.sh vagrant up k8s-master-machine
./scripts/setup.sh inventory generate
./scripts/setup.sh kind setup

# 2. Install cert-manager first (required by kube-prometheus-stack CRDs)
./scripts/setup.sh kind utils certmanager

# 3. Deploy the full monitoring stack
#    Installs: kube-prometheus-stack, Alloy APM, Loki, Tempo, Pyroscope
./scripts/setup.sh kind utils monitoring

# 4. Build and deploy the LGTM demo application
docker build -t lgtm-testing-backend:latest examples/lgtm-testing/backend
docker build -t lgtm-testing-frontend:latest examples/lgtm-testing/frontend

kubectl apply -f examples/lgtm-testing/k8s/namespace.yaml
kubectl apply -f examples/lgtm-testing/k8s/postgres.yaml
kubectl apply -f examples/lgtm-testing/k8s/backend.yaml
kubectl apply -f examples/lgtm-testing/k8s/frontend.yaml
kubectl -n lgtm-testing wait --for=condition=ready pod \
  -l app.kubernetes.io/part-of=lgtm-testing --timeout=120s

# 5. Seed test data
kubectl -n lgtm-testing exec -it deploy/lgtm-testing-backend -- \
  curl -s -X POST http://localhost:8000/api/seed/

# 6. Generate traffic for each observability scenario
# Normal traces
kubectl -n lgtm-testing exec -it deploy/lgtm-testing-backend -- \
  curl -s http://localhost:8000/api/todos/?owner_id=1

# Auth failures → error spans in Tempo
kubectl -n lgtm-testing exec -it deploy/lgtm-testing-backend -- \
  curl -s -X POST http://localhost:8000/api/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"alice","password":"WRONG"}'

# CPU flamegraph → Pyroscope
kubectl -n lgtm-testing exec -it deploy/lgtm-testing-backend -- \
  curl -s "http://localhost:8000/api/bottleneck/cpu-intensive?iterations=500000"

# 7. Open Grafana and explore (correlate Traces ↔ Logs ↔ Profiles)
#    Grafana is exposed via Ingress at grafana.local (configure in master.yaml)
echo "Access Grafana at: http://grafana.local"
echo "Data sources: Prometheus, Loki, Tempo, Pyroscope"
```

> See [`examples/lgtm-testing/README.md`](../examples/lgtm-testing/README.md) for the full test scenario guide and custom metric reference.

### 7. RKE2 Standalone on Vagrant / Remote VPS

```bash
# Vagrant: provision VMs, generate inventory (Remote VPS: `inventory set-remote`)
./scripts/setup.sh vagrant up k8s-master-machine k8s-worker-machine-1
./scripts/setup.sh inventory generate
./scripts/setup.sh inventory ping

# Review rke2Cluster (version, cni, loadBalancer, ingress, tlsSANs)
./scripts/setup.sh config edit

# Setup RKE2 (master first, then workers)
./scripts/setup.sh rke2 setup --host k8s-master-machine
./scripts/setup.sh rke2 setup --host k8s-worker-machine-1

# Get kubeconfig
ssh vagrant@192.168.56.99 'sudo cat /etc/rancher/rke2/rke2.yaml' > ~/.kube/config
sed -i "s/127.0.0.1/192.168.56.99/g" ~/.kube/config

# Utilities and teardown
./scripts/setup.sh rke2 utils certmanager gitops ingress_test
./scripts/setup.sh rke2 destroy
```

### 8. RKE2 High-Availability (HA)

```bash
# 1. Edit inventory with HA groups (ha_master_init / ha_master_join / ha_worker)
# 2. Review the HA datastore in master.yaml (there is no enable switch or replica count:
#    the inventory groups decide how many control-plane nodes you get)
./scripts/setup.sh config edit
# Set: rke2Cluster.highAvailability.dataStorage.type: etcd   # etcd | postgres

# 3. Run HA setup, then teardown when done
./scripts/setup.sh rke2 ha-setup
./scripts/setup.sh rke2 destroy
```

---

## Available Setup Options

Cluster setup reads `kindCluster`, `k3sCluster` or `rke2Cluster` from `ansible/inventories/host_vars/master.yaml` (K3s / RKE2 worker nodes read `worker.yaml`: `version`, `tlsSANs`, `nodeLabels`, `nodeTaints`). List what each distribution supports, what is still in development, and the current values:

```bash
./scripts/setup.sh config --list          # or: config --list kind | k3s | rke2
```

| Distribution | Supported options | In development (not read by the playbooks yet) |
|--------------|-------------------|-----------------------------------------------|
| Kind (`kind setup`) | `numberOfNodes`, `image`, `networking` (CNI: calico / flannel / cilium; kubeProxyMode), `loadbalancer` (cloud-provider-kind / metallb / cilium-ipam-lb), `ingress` (traefik: ports, allowCrossNamespace, dashboard), `apigateway` (traefik), `networkForwarding` | archived: ingress nginx / kong / cilium, Gateway API kong / cilium (see the archive note) |
| K3s (`k3s setup`, `k3s ha-setup`) | `version`, `highAvailability.dataStorage` (etcd / postgres), `tlsSANs`, `nodeLabels`, `nodeTaints`, `cni` (flannel / calico / cilium), `loadBalancer` (servicelb / metallb), `ingress` (traefik: dashboard, gateway) | `multus`, `ccm`, `highAvailability.clusterLB` (informational: bring your own HAProxy / Kube-VIP), ingress classes other than traefik |
| RKE2 (`rke2 setup`, `rke2 ha-setup`) | `version`, `highAvailability.dataStorage` (etcd / postgres), `tlsSANs`, `nodeLabels`, `nodeTaints`, `cni` (canal / calico / cilium / flannel), `loadBalancer` (servicelb / metallb), `ingress` (traefik, HelmChartConfig values) | archived: `ingress-nginx`; `multus`, `ccm`, `highAvailability.clusterLB` (informational: bring your own HAProxy / Kube-VIP) |

> [!NOTE]
>
> **Archived (2026-11-20): ingress / Gateway API controllers other than Traefik.** NGINX, Kong and Cilium ingress, Kong and Cilium Gateway API, and RKE2 `ingress-nginx` changed too often to keep working, so Kubewekend supports **Traefik only**. They are archived, not deleted: the Kind tasks stay commented out in `ansible/kind-playbook.yaml`, the test templates moved to `ansible/templates/archives/`, and the version pins are commented-out `VERSION_REGISTRY` entries. Cilium is still supported as CNI and as the Kind `cilium-ipam-lb` load balancer. `kind setup` / `rke2 setup` warn when `master.yaml` selects an archived class. Details: the archive note above `SETUP_REGISTRY_KIND` in `setup.sh`.

The tables live in `SETUP_REGISTRY_KIND` / `SETUP_REGISTRY_K3S` / `SETUP_REGISTRY_RKE2` in `scripts/lib/options.sh`; cluster keys without an entry are shown as in development automatically. Keep them in sync with the setup playbooks.

---

## Available Utility Tags

Used with `kind utils <tags...>` `k3s utils <tags...>` or `rke2 utils <tags...>`. A tag only installs when its block is enabled in `ansible/inventories/host_vars/master.yaml` (`utilities.<key>.enable: true`); the CLI warns about disabled tags and rejects unknown ones.

List every tag with its `master.yaml` key, supported options, options still in development, and the current values from `master.yaml`:

```bash
./scripts/setup.sh kind utils --list   # also: `utils list` or `utils -l`, same output for k3s / rke2
```

The tag list lives in one registry (`UTILITY_REGISTRY` in `scripts/lib/utilities.sh`); keep it in sync with the tags in `k8s-utilities-playbook.yaml`.

| Tag | Description | Playbook |
|-----|-------------|----------|
| `ingress_test` | Deploy test nginx with ingress (`ingressClass: traefik`) | `k8s-utilities-playbook.yaml` |
| `apigateway_test` | Deploy API Gateway test with weighted routing (`gatewayClass: traefik`) | `k8s-utilities-playbook.yaml` |
| `certmanager` | Install cert-manager (v1.19.2) | `k8s-utilities-playbook.yaml` |
| `dashboard` | Install K8s dashboard (`kubernetes-dashboard` / `headlamp` / `rancher`) | `k8s-utilities-playbook.yaml` |
| `storage` | Install Longhorn distributed block storage (v1.11.1, `longhorn-system`) with optional iSCSI / NFS node setup, or the local-path-provisioner (v0.0.37) with `type: local-path`. `test.enable` deploys an nginx Pod with a 2Gi RWO PVC (StorageClass named after `type`) to verify provisioning | `k8s-utilities-playbook.yaml` |
| `secret_management` | Install Vault (v0.32.0) or OpenBao (v0.30.1) in `dev` or `standalone` mode (`config.mode`), with the optional Vault agent injector (`config.injector`) | `k8s-utilities-playbook.yaml` |
| `k8s_extensions` | Install Reflector, Reloader, External Secrets Operator | `k8s-utilities-playbook.yaml` |
| `gitops` | Install ArgoCD (v9.1.3) with Image Updater + Extensions, or Flux (v2.7.5) with Weave GitOps UI and Kargo | `k8s-utilities-playbook.yaml` |
| `security` | Install a policy engine (Kyverno or OPA Gatekeeper) | `k8s-utilities-playbook.yaml` |
| `monitoring` | Install full LGTM stack: kube-prometheus-stack (Prometheus, Grafana, Alertmanager: `prometheus.*`, `grafana.*`), Alloy APM, Loki, Tempo, Pyroscope | `k8s-utilities-playbook.yaml` |
| `service_mesh` | Install Istio (`base`, `istiod`, `cni`, `ztunnel`): sidecar and ambient data planes together | `k8s-utilities-playbook.yaml` |
| `csi` | Install extra storage drivers: the NFS CSI driver (`storage.csi.nfs`) and COSI (`storage.csi.cosi`) | `k8s-utilities-playbook.yaml` |
| `metrics_server` | Install metrics-server for `kubectl top` and the HPA (Kind only, `metricsServer.enable`) | `k8s-utilities-playbook.yaml` |
| `scaling` | Install KEDA (`scaling.keda.enable`) | `k8s-utilities-playbook.yaml` |
| `idp` | Install Crossplane (`idp.crossplane.enable`) | `k8s-utilities-playbook.yaml` |
| `object_storage` | Install an S3-compatible object store: `type: garage` or `seaweedfs` (`storageClassName`, `ingressClass`, hosts per type) | `k8s-utilities-playbook.yaml` |
| `operator` | Install the CloudNativePG operator (`postgresql.enable`) and the OpenSearch operator (`opensearch.enable`); with `demo.enable` each also applies a small demo cluster | `k8s-utilities-playbook.yaml` |

**In development**: nothing at the moment. An option documented in `master.yaml` before the playbook reads it is shown as "in dev" by `utils --list`. Features Kubewekend does not support (DNS, global load balancing, backup, chaos engineering, schedulers, workflows, rollouts, GPU, Dex, Pinniped, Falco) are kept as comments in `master.yaml`. `utils --list` shows the up-to-date list.

Multiple tags can be combined:

```bash
./scripts/setup.sh kind utils certmanager dashboard gitops
./scripts/setup.sh k3s utils ingress_test apigateway_test k8s_extensions
# Full observability stack
./scripts/setup.sh kind utils monitoring
# Security (policy engine + identity provider)
./scripts/setup.sh k3s utils security
```

---

## Project Structure

```
scripts/
├── setup.sh              # Entry point: paths, the `source` lines for lib/, show_help and main
├── lib/                  # One file per concern, functions and tables only (see "Code layout")
├── README.md             # This documentation
├── checks/               # Pre-commit checks for setup.sh (see "Checks before you commit")
│   ├── check_setup.py    # The checks
│   └── stale-phrases.txt # Wording that was corrected once and must not come back
└── legacy/               # Legacy v1 scripts (Kind only)
    ├── operate-kind-cluster.sh   # Auto-generate inventory from Vagrant
    ├── hook-up-ip.sh             # VirtualBox NAT network setup
    ├── return-to-nat.sh          # Revert VMs to default NAT
    └── README.md                 # Legacy documentation

ansible/
├── k3s-playbook.yaml             # K3s standalone setup
├── k3s-ha-playbook.yaml          # K3s HA setup (embedded etcd / external postgres)
├── k3s-remove-playbook.yaml      # K3s teardown
├── rke2-playbook.yaml            # RKE2 standalone setup
├── rke2-ha-playbook.yaml         # RKE2 HA setup (embedded etcd / external postgres)
├── rke2-remove-playbook.yaml     # RKE2 teardown
├── kind-playbook.yaml            # Kind setup (CNI, LB, ingress, gateway)
├── k8s-utilities-playbook.yaml   # Post-cluster utilities (cert-manager, vault, monitoring, gitops, etc.)
├── inventories/
│   ├── hosts                     # Ansible inventory (auto-generated or manual)
│   └── host_vars/
│       ├── master.yaml           # Master node config (Kind + K3s + RKE2 + utilities)
│       └── worker.yaml           # Worker node config (K3s + RKE2)
└── templates/
    ├── k3s-config.yaml.j2
    ├── rke2-config.yaml.j2
    ├── rke2-flannel-config.yaml.j2
    ├── rke2-traefik-config.yaml.j2
    ├── kind-config.yaml.j2
    ├── kube-prometheus-stack-values.yaml.j2
    ├── alloy-values.yaml.j2
    ├── loki-values.yaml.j2
    ├── tempo-values.yaml.j2
    ├── pyroscope-values.yaml.j2
    ├── longhorn-iscsi-installation.yaml.j2
    ├── longhorn-nfs-installation.yaml.j2
    ├── ingress-test-deployment.yaml.j2
    ├── apigateway-test-deployment.yaml.j2
    ├── pod-with-pvc.yaml.j2
    └── archives/                 # archived templates (RKE2 ingress-nginx, NGINX / Kong / Cilium test deployments)

examples/
└── lgtm-testing/                 # Full-stack LGTM observability demo app
    ├── backend/                  # FastAPI + OpenTelemetry + Pyroscope
    ├── frontend/                 # Nginx + HTML test dashboard
    ├── k8s/                      # Kubernetes manifests (namespace, postgres, backend, frontend)
    ├── docker-compose.yaml       # Local development (all services)
    └── docker-compose.k8s.yaml   # K8s-oriented compose variant
```

---

## Configuration Files

| File | Purpose |
|------|---------|
| `.env` | SSH credentials (from `template.env`) |
| `ansible/inventories/hosts` | Ansible inventory (hosts, groups, SSH config) |
| `ansible/inventories/host_vars/master.yaml` | **Primary config** — Kind networking, K3s/RKE2 version/CNI/LB/ingress, utilities toggles |
| `ansible/inventories/host_vars/worker.yaml` | Worker-specific config (K3s/RKE2 version, labels, taints) |
| `ansible.cfg` | Ansible SSH options (host key checking disabled) |
| `Vagrantfile` | VM definitions (init master + 2 join masters + 3 workers, VirtualBox) |

Key settings in `master.yaml`:

```yaml
# Kind
kindCluster.image: "kindest/node:v1.36.4"
kindCluster.ingress.class: "traefik"     # traefik (nginx, cilium, kong archived)
kindCluster.loadbalancer.type: "cloud-provider-kind"  # metallb | cloud-provider-kind

# K3s
k3sCluster.version: "v1.36.5+k3s1"
k3sCluster.cni.type: "flannel"           # flannel | calico | cilium
k3sCluster.loadBalancer.type: "servicelb" # servicelb | metallb
k3sCluster.ingress.class: "traefik"
k3sCluster.highAvailability.dataStorage.type: "etcd" # etcd | postgres

# RKE2
rke2Cluster.version: "v1.36.5+rke2r1"
rke2Cluster.cni.type: "canal"             # canal | flannel | calico | cilium
rke2Cluster.loadBalancer.type: "servicelb" # servicelb | metallb
rke2Cluster.ingress.class: "traefik"      # traefik (ingress-nginx archived)
rke2Cluster.highAvailability.dataStorage.type: "etcd" # etcd | postgres

# Utilities
utilities.certmanager.enable: true
utilities.storage.enable: true
utilities.storage.type: "longhorn"       # longhorn | local-path
utilities.storage.test.enable: true      # nginx Pod + 2Gi RWO PVC to verify the StorageClass
utilities.gitops.type: "argocd"          # argocd | flux
utilities.dashboard.type: "headlamp"     # kubernetes-dashboard | headlamp | rancher
utilities.secretManagement.type: "vault" # vault | openbao
utilities.security.policy.type: "kyverno"  # kyverno | opa-gatekeeper
utilities.objectStorage.type: "garage"   # garage | seaweedfs
utilities.idp.crossplane.enable: false

# Monitoring (LGTM stack)
utilities.monitoring.enable: true
utilities.monitoring.prometheus.size: "5Gi"
utilities.monitoring.grafana.ingress.host: "grafana.kubewekend.local"
utilities.monitoring.apm.enable: true          # Alloy APM collector
utilities.monitoring.logging.enable: true      # Loki log aggregation
utilities.monitoring.tracing.enable: true      # Tempo distributed tracing
utilities.monitoring.profiling.enable: true    # Pyroscope continuous profiling
utilities.monitoring.apm.config.clusterName: "kubeweekend"

# Service Mesh
utilities.serviceMesh.enable: true      # Istio with the sidecar and ambient data planes
```

---

## Contributing

When adding new features to the CLI:

1. **Add a new command in its own file**, `scripts/lib/<name>.sh`, following the pattern: `cmd_<name>()` for dispatch + `cmd_<name>_help()` for documentation, and `<name>_<subcommand>()` for the work
2. **Register** it: add its `source` line to `scripts/setup.sh` (the `libs` check fails if you forget) and its case to `main()`
3. **Use** `parse_ansible_opts` and `run_ansible_playbook` for any ansible-based operations
4. **Add confirmation** via `confirm()` for destructive operations
5. **Update this README** with the new command, subcommands, and examples
6. **Test** with `--dry-run` before running against real infrastructure

```bash
# Pattern for adding: "monitoring" command
cmd_monitoring_help() { ... }
cmd_monitoring() {
    local sub="${1:-help}"; shift || true
    case "$sub" in
        setup)   monitoring_setup "$@" ;;
        *)       cmd_monitoring_help ;;
    esac
}
# Add to main(): monitoring) cmd_monitoring "$@" ;;   and to setup.sh: source "$SCRIPT_DIR/lib/monitoring.sh"
```

### Code layout

`setup.sh` is only the entry point (paths, the `source` lines, `show_help` and `main`). Everything else lives in
`scripts/lib/`, one concern per file, so a problem in `kind setup` is in `lib/kind.sh`, not somewhere in 2,700 lines.
The files hold functions and tables only: nothing runs until `main` calls it.

| File | What is in it |
|------|---------------|
| `lib/core.sh` | Colours, `info` / `warn` / `error` / `header` / `confirm`, `require_cmd`, `load_env`, the table helpers (`_row`, `_sec`, `_badge`) |
| `lib/debug.sh` | The `--debug` mode (see [Debugging](#debugging)) |
| `lib/yaml.sh` | Pure-bash YAML readers for `master.yaml` / `worker.yaml` (`_yaml_get`, `_yaml_has`, ...) |
| `lib/ansible.sh` | `parse_ansible_opts`, `run_ansible_playbook` and `run_utils`, shared by `kind`, `k3s` and `rke2` |
| `lib/utilities.sh` | `UTILITY_REGISTRY` (one entry per utility tag) and `utils --list` |
| `lib/options.sh` | `SETUP_REGISTRY_*` (options per distribution), archived ingress classes, `REMOVED_KEYS` and their warnings |
| `lib/config.sh`, `lib/config_show.sh` | The `config` command: `--list`, `validate`, and the `show` summary tables |
| `lib/kind.sh`, `lib/k3s.sh`, `lib/rke2.sh` | The distribution commands (`setup`, `ha-setup`, `destroy`, `utils`) |
| `lib/env.sh`, `vagrant.sh`, `inventory.sh`, `network.sh`, `quickstart.sh` | One command each |
| `lib/vagrant_config.sh`, `lib/vagrant_report.rb` | `vagrant config`: show, edit and set CPUs, memory and box per role; the Ruby file reads the machine list from the `Vagrantfile` |
| `lib/doctor.sh`, `lib/plan.sh`, `lib/completion.sh` | `doctor` (is this machine and config ready), `plan` (what the next setup would build) and the generated shell completion |
| `lib/versions_registry.sh`, `lib/versions.sh` | The pinned-versions table (`VERSION_REGISTRY`), and `versions list` / `bump` / `sync` |

A command `foo` lives in `lib/foo.sh` as `cmd_foo`, `cmd_foo_help` and `foo_<subcommand>`. Functions are found by name
(`grep -rn '^kind_setup' scripts/`), and the `libs` check fails when a lib is not sourced or a function name is defined
twice.

### Debugging

```bash
./scripts/setup.sh --debug kind setup --dry-run        # --debug must be the first argument
KUBEWEKEND_DEBUG=1 ./scripts/setup.sh config validate   # the same, from the environment
KUBEWEKEND_DEBUG_LOG=/tmp/kw.log ./scripts/setup.sh --debug k3s setup --host k8s-master-machine
```

Debug mode traces every command as `+ file.sh:LINE function(): command`, so you can see which lib and line is running.
When something fails unexpectedly it prints the failing source line and the call stack **once**, for the innermost
failure (the same failure then travels up through every caller):

```text
[DEBUG] command failed (exit 1) at scripts/lib/kind.sh:83
         run_ansible_playbook "kind-playbook.yaml" "install_common,setup_kind"
         call stack, innermost first:
           kind_setup()  called from scripts/lib/kind.sh:72
           cmd_kind()  called from scripts/setup.sh:151
           main()  called from scripts/setup.sh:176
```

(The line numbers are from the time of writing.) `KUBEWEKEND_DEBUG_LOG=<file>` writes the trace to a file instead of the
terminal: a single `config validate` traces about 17,000 lines, so use a file for anything longer. The debug output goes to
stderr and nothing else changes: stdout and the exit code are identical with and without `--debug`.

Other useful tools when something looks wrong: `--dry-run` shows the ansible command without running it,
`./scripts/setup.sh config validate` finds settings in `master.yaml` that no playbook reads, and
`python3 scripts/checks/check_setup.py --only registry` checks the registries against the playbooks.

### Checks before you commit

`scripts/checks/check_setup.py` runs as a pre-commit hook (`kubewekend-setup-checks`) whenever you touch `setup.sh`, the
playbooks, `master.yaml`, the docs or the hook configuration. It needs only `python3`, takes a few seconds and uses no
cluster. Every problem is printed as `file:line: message`.

| Check | What it catches |
|-------|-----------------|
| `syntax` | `bash -n` errors in `setup.sh` and every `scripts/lib/*.sh` |
| `shellcheck` | Findings at `warning` level or above. The libs are linted as one script (each `lib/*.sh` spliced into `setup.sh` at its `source` line) because shellcheck does not report problems inside sourced files; findings point at the real file and line. Skipped with a notice when `shellcheck` is not installed (`apt install shellcheck` or `pip install shellcheck-py`). Change the level with `SHELLCHECK_SEVERITY` (`error`, `warning` or `style`) |
| `libs` | A `lib/*.sh` that `setup.sh` never sources, a `source` line that points at a missing file, or a function defined in two files (the later one would silently win) |
| `registry` | A tag in `k8s-utilities-playbook.yaml` with no `UTILITY_REGISTRY` entry (and the reverse), a registry entry whose `master.yaml` key does not exist, or a `SETUP_REGISTRY_*` option that is not a key of its cluster block |
| `yaml-layout` | A column-0 comment or stray line inside a `master.yaml` / `worker.yaml` block. The shell YAML helpers stop reading a block there, so `config` and `plan` silently lose everything below it. Indent such comments by two spaces |
| `stale-phrases` | Wording listed in `stale-phrases.txt` (for example the old instruction to switch HA on in `master.yaml`), anywhere in the tracked docs, scripts and playbooks |
| `cli` | Every help screen and listing exits 0 with output, `config validate`, `plan` and `completion` run, and `--dry-run` works for each distribution when `ansible-playbook` is installed |
| `vagrant` | The `VM_SIZES` block `vagrant config set` edits: one `"role" => { cpus: N, memory: N, box: "NAME" },` line per role, no hard-coded `config.memory` / `config.cpus` / `config.vm.box`, no reference to a role that does not exist, and `ruby -c` when ruby is installed |
| `master-keys` | A `utilities.*` key that the playbook or a template reads but `master.yaml` does not define (Ansible's `default()` would hide it, so a moved key is silently ignored), or a whole block read as one value |
| `config-show` | A `UTILITY_REGISTRY` tag whose `utilities` block `config show` does not read (no row in the summary), or a block `config show` reads that no tag names (a removed block) |
| `completion` | The generated completion script is valid bash and lists every command of `main()`, every `UTILITY_REGISTRY` tag and every flag of `parse_ansible_opts` |

```bash
python3 scripts/checks/check_setup.py                     # everything
python3 scripts/checks/check_setup.py --only registry     # one check
python3 scripts/checks/check_setup.py --skip shellcheck   # all but one
pre-commit run kubewekend-setup-checks --all-files        # the same, through pre-commit
```

**Adding a utility** (the case these checks exist for): add the tag in `k8s-utilities-playbook.yaml`, a block under
`utilities:` in `master.yaml`, one `UTILITY_REGISTRY` entry in `scripts/lib/utilities.sh`, and a row in the `config show` summary
(`scripts/lib/config_show.sh`). The `registry` and `config-show` checks name whichever of the four you forgot. **Fixing a stale sentence in more than one place?** Add one line to `stale-phrases.txt` so the next
copy is caught at commit time.
