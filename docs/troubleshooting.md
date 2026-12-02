---
title: Troubleshooting
description: "Fix common Kubewekend problems: out-of-memory bootstrap failures, pending PVCs, busy ports after Kind, archived ingress classes and VirtualBox errors."
nav_order: 7
permalink: /docs/troubleshooting/
---

# Troubleshooting Kubewekend
{: .no_toc }

Common problems, what causes them, and how to fix them.
{: .fs-5 .fw-300 }

1. TOC
{:toc}

## A node fails to bootstrap or a Pod is killed with `Error 137`

**Cause:** not enough memory. RKE2 masters need at least 2 CPU and 2 GB RAM; utilities such as monitoring need more.

**Fix:** give the role more with `./scripts/setup.sh vagrant config set <master|master-join|worker> --memory MB` (or `--cpus N`), then `./scripts/setup.sh vagrant reload <machine>`; on a VPS, size the server up. See [node sizing]({% link docs/getting-started/index.md %}#node-sizing).

## A utility tag does nothing

**Cause:** its block is disabled in `master.yaml`.

**Fix:** set `utilities.<key>.enable: true`. The CLI prints a warning for disabled tags; check with `./scripts/setup.sh config show`.

## A PVC or a standalone Vault / OpenBao Pod stays `Pending`

**Cause:** no StorageClass matches the claim.

**Fix:** install [storage]({% link docs/utilities/storage.md %}) first, and check `kubectl get storageclass`.

## Ports 80 / 443 are still busy after a local Kind lab

**Cause:** the `socat-netforward-port-80/443` services created by `networkForwarding`.

**Fix:** `./scripts/setup.sh kind destroy`, or `sudo systemctl disable --now socat-netforward-port-80 socat-netforward-port-443`.

## `kind setup` or `rke2 setup` warns about an archived class

**Cause:** `master.yaml` selects an ingress or gateway controller other than Traefik (NGINX, Kong, Cilium, RKE2 `ingress-nginx`). They are archived.

**Fix:** set the class to `traefik`.

## `versions sync` fails in pre-commit

**Cause:** a pinned version was changed in one place only, or a registry pattern no longer matches.

**Fix:** use `./scripts/setup.sh versions bump <component> <version>` to change every location, then commit the regenerated tables.

## VirtualBox problems

- [Error when setting up VirtualBox on Ubuntu](https://wiki.xeusnguyen.xyz/Tech-Second-Brain/Operation-System/Linux/Awesome-Linux-Troubleshoot#error-when-setup-virtualbox-in-ubuntu)
- [VMSetError: VirtualBox can't enable the AMD-V extension](https://wiki.xeusnguyen.xyz/Tech-Second-Brain/Operation-System/Linux/Awesome-Linux-Troubleshoot#vmseterror-virtualbox-cant-enable-the-amd-v-extension)
- Use another Vagrantfile with `VAGRANT_VAGRANTFILE=Vagrantfile.ceph vagrant up <machine>` ([why](https://stackoverflow.com/questions/17308629/specify-vagrantfile-path-explicity-if-not-plugin)).

## HCP Vagrant (Vagrant Cloud) is deprecated soon

>[!WARNING]
>HashiCorp is deprecating and shutting down HCP Vagrant (formerly Vagrant Cloud), with servers shutting down permanently on December 31, 2026. Read detail at [Vagrant - Deprecation of HCP Vagrant](https://developer.hashicorp.com/hcp/docs/vagrant/hcp-vagrant-eol)

**Cause:** If you are new to use `Vagrant`, it can't pull the box when that isn't available with definied name in `Vagrantfile`.

**Fix:** You can try to build the box for vagrant, or you can get the reference from another repository. Explore detail at [Link](https://wiki.xeusnguyen.xyz/Tech-Second-Brain/Personal/Awesome-Vagrant#convert-ova-to-vagrant-host).

Still stuck? [Open an issue]({{ site.repo_url }}/issues/new/choose).
