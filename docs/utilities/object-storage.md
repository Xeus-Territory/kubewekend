---
title: Object storage
description: "S3-compatible object storage for Kubewekend clusters with Garage or SeaweedFS: install it, create a bucket, and use it with the AWS CLI."
parent: Utilities
nav_order: 5
---

# Object storage: Garage and SeaweedFS
{: .no_toc }

Run a small S3-compatible object store inside the cluster with Garage or SeaweedFS, then create a bucket and use it with the AWS CLI.
{: .fs-5 .fw-300 }

1. TOC
{:toc}

## Choose a store

Pick one with `utilities.objectStorage.type`. Both give you an S3 API behind your ingress, so the same S3 client works with either.

| `type` | What it installs | Good for | Access out of the box |
|--------|------------------|----------|-----------------------|
| `garage` | Garage (OCI Helm chart) in the `garage` namespace: one node, replication factor 1 | A light S3 store for small, self-hosted setups | None: you create a key and a bucket |
| `seaweedfs` | SeaweedFS (Helm chart) in the `seaweedfs` namespace: master, volume, filer, S3 gateway and admin UI | Learning how a distributed store is built (files, S3 and more) | The `admin` and `read` keys from `master.yaml` |

```yaml
utilities:
  objectStorage:
    enable: true
    type: "garage"                  # garage | seaweedfs
    ingressClass: "traefik"
    storageClassName: "local-path"  # must exist in the cluster, see Storage
```

> [!NOTE]
>
> Both stores use `s3.kubewekend.local` as the S3 host by default, so install one type at a time. The hostnames in these guides (`*.kubewekend.local`) must resolve to your ingress address, for example with an entry in `/etc/hosts`. The volumes come from `storageClassName`: use `local-path` from the [Storage]({% link docs/utilities/storage.md %}) utility, or any StorageClass of your cluster.

## Install

Set `enable: true` and the `type` in `master.yaml`, then run the tag on your distribution:

```bash
./scripts/setup.sh k3s utils object_storage
```

## Garage

The playbook installs Garage as a single node with replication factor 1, and starts it with `--single-node`, so Garage configures its own cluster layout. It does not create an access key or a bucket: you do that with the `garage` command inside the Pod.

```yaml
utilities:
  objectStorage:
    garage:
      dbEngine: "lmdb"              # lmdb | sqlite
      s3API:
        region: "garage"
        host: "s3.kubewekend.local"
        wildcard: "*.s3.kubewekend.local"       # virtual-hosted-style buckets
        rootDomain: ".s3.kubewekend.local"
      s3Web:
        host: "s3-web.kubewekend.local"
        wildcard: "*.s3-web.kubewekend.local"
        rootDomain: ".s3-web.kubewekend.local"
      webAdmin:
        host: "garage.kubewekend.local"
      persistence:
        metaSize: "100Mi"
        dataSize: "100Mi"
```

> [!NOTE]
>
> `s3Web` is the **static website** endpoint of Garage and not an admin console: it serves a bucket that has website access turned on, at `<bucket>.s3-web.kubewekend.local`. The sizes above are small on purpose: raise `persistence.dataSize` before you store real data.
>
> `webAdmin` is the actual endpoint for admin console, and it will need `admin-token` to login inside. By default, when setup Garage with `kubewekend`, It will bootstrap the `admin-token` and save to project location with name `garage-admin-token.txt`.

BTW, you can also create `admin-token` by yourself with command

```bash
kubecctl exec -n garage garage-0 -- /garage admin-token create
```

### Create a key and a bucket

```bash
# One node, layout assigned
kubectl exec -n garage garage-0 -- /garage status

# Create an access key: note the Key ID and the Secret key it prints
kubectl exec -n garage garage-0 -- /garage key create demo-key

# Create a bucket and let the key use it
kubectl exec -n garage garage-0 -- /garage bucket create demo
kubectl exec -n garage garage-0 -- /garage bucket allow demo --read --write --owner --key demo-key
```

### Use it with the AWS CLI

Garage's S3 region is `garage`. Put the Key ID and the Secret key from `key create` in a dedicated profile, so your own AWS settings stay untouched:

```bash
aws configure set aws_access_key_id <Key ID> --profile kubewekend
aws configure set aws_secret_access_key <Secret key> --profile kubewekend
aws configure set region garage --profile kubewekend

echo "hello" > hello.txt
aws --profile kubewekend --endpoint-url http://s3.kubewekend.local s3 cp hello.txt s3://demo/
aws --profile kubewekend --endpoint-url http://s3.kubewekend.local s3 ls s3://demo/
```

>[!NOTE]
> You can also set the environment to interact with bucket with `awscli`

```bash
export AWS_ENDPOINT_URL='http://s3.kubewekend.local'
export AWS_DEFAULT_REGION='garage'
export AWS_ACCESS_KEY_ID='$ACCESS_KEY_ID'
export AWS_SECRET_ACCESS_KEY='$ACCESS_SECRET_KEY'
```

## SeaweedFS

SeaweedFS splits the work between a few components. The playbook turns on a single master with replication off, and the S3 gateway and the admin UI behind your ingress.

| Component | What it does |
|-----------|--------------|
| Master | Tracks where data volumes live across the cluster, so a request knows which server to ask |
| Volume | Stores the raw file bytes on disk and finds each one with a single read |
| Filer | Tracks which files and S3 buckets exist (names, folders, permissions) and maps them to internal file IDs |
| S3 gateway | Speaks the S3 protocol and sits on top of the filer |
| Admin | The web UI to inspect the cluster |

```yaml
utilities:
  objectStorage:
    seaweedfs:
      master:
        data: { type: "persistentVolumeClaim", size: "1Gi" }
      volume:
        dataDirs: { name: data, type: "persistentVolumeClaim", size: "1Gi", maxVolumes: 0 }
      filer:
        data: { type: "persistentVolumeClaim", size: "1Gi" }
      s3:
        enabled: true
        enableAuth: true
        host: "s3.kubewekend.local"
        credentials:
          admin: { accessKey: admin, secretKey: kubewekend }   # full access
          read: { accessKey: read, secretKey: kubewekend }     # read and list only
      admin:
        host: "seaweedfs.kubewekend.local"
        password: kubewekend           # login for the admin UI (user: admin)
```

S3 authentication is on, so only the two keys above can reach the gateway. Change the sample secrets before you expose the host beyond your own machine.

### Use it with the AWS CLI

Use the `admin` key to create a bucket, and the `read` key to see that it can list but not write:

```bash
aws configure set aws_access_key_id admin --profile kubewekend
aws configure set aws_secret_access_key kubewekend --profile kubewekend
aws configure set region us-east-1 --profile kubewekend

aws --profile kubewekend --endpoint-url http://s3.kubewekend.local s3 mb s3://demo
echo "hello" > hello.txt
aws --profile kubewekend --endpoint-url http://s3.kubewekend.local s3 cp hello.txt s3://demo/
aws --profile kubewekend --endpoint-url http://s3.kubewekend.local s3 ls s3://demo/
```

>[!NOTE]
> You can also set the environment to interact with bucket with `awscli`
```bash
export AWS_ENDPOINT_URL='http://s3.kubewekend.local'
export AWS_DEFAULT_REGION='us-east-1'
export AWS_ACCESS_KEY_ID='$ADMIN_ACCESS_KEY_ID' # admin | read
export AWS_SECRET_ACCESS_KEY='$ADMIN_SECRET_ACCESS_KEY' # kubewekend
```

Open `seaweedfs.kubewekend.local` and log in as `admin` to browse the master, the volumes and the filer.

## Verify

Whatever the store, the checks are the same:

```bash
# Pods Running and PVCs Bound
kubectl get pods,pvc -n garage        # or: -n seaweedfs
# The ingress has the S3 host
kubectl get ingress -A | grep s3.kubewekend.local
# The object you uploaded comes back
aws --profile kubewekend --endpoint-url http://s3.kubewekend.local s3 cp s3://demo/hello.txt -
```

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Pods `Pending` | The PVCs wait for a StorageClass that does not exist | Install the [Storage]({% link docs/utilities/storage.md %}) utility, or set `storageClassName` to a class you have |
| The S3 host does not answer | The name does not resolve to the ingress | Add it to `/etc/hosts`, check `kubectl get ingress -A` |
| `AccessDenied` on Garage | The key has no permission on the bucket | Run `garage bucket allow <bucket> --read --write --owner --key <key>` |
| Garage rejects the signature | The client uses another region | Set the region to `garage` |
| `AccessDenied` on SeaweedFS | The `read` key cannot write | Use the `admin` key for writes |
| Requests reach the wrong store after you changed the type | Both releases are still installed and both ingresses claim the S3 host | Uninstall the old one: `helm uninstall garage -n garage` or `helm uninstall seaweedfs -n seaweedfs` |

## Learn more

- Ask for buckets from Kubernetes, like a PVC but for objects: [Buckets with COSI]({% link examples/object-storage-cosi/README.md %})
- Put it to work: back up a PostgreSQL cluster to either store and restore it, in [PostgreSQL backup and restore]({% link examples/postgresql-backup-restore/README.md %})
- [Garage quick start](https://garagehq.deuxfleurs.fr/documentation/quick-start/) and [configuration reference](https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/)
- [SeaweedFS Helm chart recipes](https://github.com/seaweedfs/seaweedfs/wiki/Helm-Chart-Recipes)
- [Session 6: CSI and Ceph with Kubewekend](https://wiki.xeusnguyen.xyz/Tech-Second-Brain/Personal/Kubewekend/Kubewekend-Session-6), for the storage background
