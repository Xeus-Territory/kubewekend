# Buckets as Kubernetes objects with COSI

With CSI, a developer writes a `PersistentVolumeClaim` and gets a disk, without knowing whether Longhorn or NFS is behind it. **COSI** (Container Object Storage Interface) does the same for object storage: the developer writes a `BucketClaim` and a `BucketAccess`, and gets a bucket and a key in a Secret, without opening the console of Garage or SeaweedFS.

Suggested time: 40 minutes. It was run end to end on Kind (Kubernetes v1.36.4) with COSI v0.2.2, the SeaweedFS chart 4.57.0 (COSI driver v0.5.0) and the Garage chart 0.10.8 (Garage v2.6.0).

**Table of Content**
- [Buckets as Kubernetes objects with COSI](#buckets-as-kubernetes-objects-with-cosi)
  - [The idea: CSI for buckets](#the-idea-csi-for-buckets)
  - [What is in this folder](#what-is-in-this-folder)
  - [Before you start](#before-you-start)
    - [Install the COSI controller at a pinned version](#install-the-cosi-controller-at-a-pinned-version)
  - [Part 1: SeaweedFS, with a real COSI driver](#part-1-seaweedfs-with-a-real-cosi-driver)
    - [1. Turn the driver on](#1-turn-the-driver-on)
    - [2. Ask for a bucket](#2-ask-for-a-bucket)
    - [3. Ask for a key](#3-ask-for-a-key)
    - [4. Use it from an application](#4-use-it-from-an-application)
    - [A second, read-only key](#a-second-read-only-key)
  - [Part 2: Garage, with no official COSI driver](#part-2-garage-with-no-official-cosi-driver)
    - [Community drivers for Garage](#community-drivers-for-garage)
  - [Part 3: use the bucket from an application](#part-3-use-the-bucket-from-an-application)
  - [Clean up](#clean-up)
  - [Troubleshooting](#troubleshooting)
  - [Learn more](#learn-more)

> [!NOTE]
>
> COSI is still **alpha** (`objectstorage.k8s.io/v1alpha1`). It works, but it has sharp edges that this example points out where they bit during testing.

## The idea: CSI for buckets

| CSI (disks) | COSI (buckets) | Who writes it | What it says |
|-------------|----------------|---------------|--------------|
| `StorageClass` | `BucketClass` | Platform admin | Which driver makes buckets, and what happens to the bucket on delete (`deletionPolicy`) |
| `PersistentVolumeClaim` | `BucketClaim` | Developer | "I want a bucket" |
| `PersistentVolume` | `Bucket` | The driver (cluster-wide) | The real bucket behind the claim |
| (the pod mounts the claim) | `BucketAccessClass` | Platform admin | How access is given: a key, and driver parameters such as read-only |
| (no equivalent) | `BucketAccess` | Developer | "Give my app a key for that claim", and the name of the Secret to put it in |

The pieces that run in the cluster:

- **The COSI controller** (one per cluster, namespace `container-object-storage-system`). It watches the claims and the accesses.
- **A driver Pod per store** (a driver container plus the standard COSI *sidecar*). The driver is the only part that knows the store. It creates the bucket and the key.

The result for the application is one **Secret** with one key, `BucketInfo`: a JSON file with the bucket name, the endpoint and the key. It looks the same for every driver, so an application written for one store runs on another.

## What is in this folder

| Path | What it is |
|------|------------|
| `manifests/namespace.yaml` | The `cosi-demo` namespace |
| `manifests/seaweedfs/` | `BucketClaim`, `BucketAccess`, and a read-only `BucketAccessClass` and `BucketAccess` for SeaweedFS |
| `scripts/garage-bucket.sh` | For Garage: creates the bucket, the key and the same `BucketInfo` Secret by hand |
| `manifests/consumer/` | A small Job that reads `BucketInfo` and writes to the bucket. It is the same for both stores |

Run the commands from this folder.

## Before you start

You need a Kubernetes cluster with the object store of your choice (see [Object storage](../../docs/utilities/object-storage.md)) and the COSI controller. In `ansible/inventories/host_vars/master.yaml`:

```yaml
utilities:
  objectStorage:
    type: "seaweedfs"          # garage | seaweedfs
  storage:
    csi:
      enable: true
      cosi: true               # the COSI controller (see the warning below)
```

```bash
./scripts/setup.sh <distribution> utils storage csi object_storage      # <distribution> is kind, k3s or rke2
```

### Install the COSI controller at a pinned version

> [!WARNING]
>
> The `csi` tag installs COSI with `kubectl apply -k` on the **main branch** of the project. Main now holds a pre-alpha rewrite (`v1alpha2`): during testing it installed only the `v1alpha2` CRDs and a controller image built in December 2026. The SeaweedFS driver speaks `v1alpha1`, and enabling it failed with:
>
> ```text
> Error: UPGRADE FAILED: ... no matches for kind "BucketAccessClass" in version "objectstorage.k8s.io/v1alpha1"
> ```
>
> Use the last `v1alpha1` release, **v0.2.2**, as below.

If the `csi` tag already installed the main branch, remove it first (it deletes the COSI CRDs: only do it on a cluster with no buckets yet):

```bash
kubectl delete -k 'https://github.com/kubernetes-sigs/container-object-storage-interface/'
```

Then install the pinned release:

```bash
kubectl apply -k 'https://github.com/kubernetes-sigs/container-object-storage-interface//?ref=v0.2.2'
kubectl rollout status deployment/container-object-storage-controller -n container-object-storage-system
kubectl get crd | grep objectstorage
```

```text
bucketaccessclasses.objectstorage.k8s.io
bucketaccesses.objectstorage.k8s.io
bucketclaims.objectstorage.k8s.io
bucketclasses.objectstorage.k8s.io
buckets.objectstorage.k8s.io
```

Create the namespace of the example:

```bash
kubectl apply -f manifests/namespace.yaml
```

Now choose a store. The two parts end at the same place, and Part 3 uses the same consumer for both.

## Part 1: SeaweedFS, with a real COSI driver

SeaweedFS ships a COSI driver, and its Helm chart can deploy it.

### 1. Turn the driver on

The object-storage tag of Kubewekend installs SeaweedFS without COSI. Add it with a Helm upgrade that keeps every other value:

```bash
helm upgrade seaweedfs seaweedfs/seaweedfs --namespace seaweedfs --version 4.57.0 --reuse-values \
  --set cosi.enabled=true \
  --set cosi.enableAuth=true \
  --set cosi.endpoint=http://seaweedfs-s3.seaweedfs.svc.cluster.local:8333 \
  --set cosi.region=us-east-1
kubectl rollout status deployment/seaweedfs-objectstorage-provisioner -n seaweedfs
kubectl get bucketclass,bucketaccessclass
```

```text
NAME                                         AGE
bucketclass.objectstorage.k8s.io/seaweedfs   45s

NAME                                               AGE
bucketaccessclass.objectstorage.k8s.io/seaweedfs   45s
```

The four values:

| Value | Why |
|-------|-----|
| `cosi.enabled` | Deploys the provisioner Pod (driver + sidecar, `2/2` ready) and creates the `BucketClass` and `BucketAccessClass` named `seaweedfs` |
| `cosi.enableAuth` | The gateway of this lab has S3 authentication on (`s3.enableAuth`), so the driver must create users in it |
| `cosi.endpoint` | The address that goes into `BucketInfo`. **Without it the driver wrote `https://seaweedfs-s3.seaweedfs.svc`**, which is not this service (it is HTTP on port 8333) |
| `cosi.region` | Same: the region that goes into `BucketInfo` |

> [!NOTE]
>
> Re-running `./scripts/setup.sh ... object_storage` runs `helm upgrade --install` with only the values of the playbook, and no `--reuse-values`. Repeat the command above after it.

Do **not** restart the provisioner while you create or delete a `BucketAccess` (see [Troubleshooting](#troubleshooting)): wait until `kubectl rollout status` says it is ready.

### 2. Ask for a bucket

```bash
kubectl apply -f manifests/seaweedfs/bucketclaim.yaml
kubectl get bucketclaim photos -n cosi-demo -o jsonpath='{.status.bucketName}{"\n"}'
kubectl get bucket
```

```yaml
apiVersion: objectstorage.k8s.io/v1alpha1
kind: BucketClaim
metadata:
  name: photos
  namespace: cosi-demo
spec:
  bucketClassName: seaweedfs
  protocols:
    - s3
```

```text
seaweedfscc1e409a-f8f2-4b63-9a20-46ba6f83cc3b
NAME                                            AGE
seaweedfscc1e409a-f8f2-4b63-9a20-46ba6f83cc3b   0s
```

The driver made a bucket with a **generated name**. `kubectl get bucket` lists it: `Bucket` is cluster-wide, like a `PersistentVolume`. The developer never needs the name, because it comes in the Secret.

### 3. Ask for a key

```bash
kubectl apply -f manifests/seaweedfs/bucketaccess.yaml
kubectl get bucketaccess photos-app -n cosi-demo -o jsonpath='accessGranted={.status.accessGranted}{"\n"}'
kubectl get secret photos-bucket -n cosi-demo
```

```yaml
apiVersion: objectstorage.k8s.io/v1alpha1
kind: BucketAccess
metadata:
  name: photos-app
  namespace: cosi-demo
spec:
  bucketClaimName: photos
  bucketAccessClassName: seaweedfs
  credentialsSecretName: photos-bucket
  protocol: s3
```

```text
accessGranted=true
NAME            TYPE     DATA   AGE
photos-bucket   Opaque   1      0s
```

The driver created a user in SeaweedFS with access to the bucket, and put its key in the Secret `photos-bucket`. Look at the file (the keys are hidden here):

```bash
kubectl get secret photos-bucket -n cosi-demo -o jsonpath='{.data.BucketInfo}' | base64 -d
```

```json
{
  "metadata": {"name": "bc-73f9a99e-d453-48a8-b92d-2b426389f001", "creationTimestamp": null},
  "spec": {
    "bucketName": "seaweedfscc1e409a-f8f2-4b63-9a20-46ba6f83cc3b",
    "authenticationType": "KEY",
    "secretS3": {
      "endpoint": "http://seaweedfs-s3.seaweedfs.svc.cluster.local:8333",
      "region": "us-east-1",
      "accessKeyID": "DDB7...",
      "accessSecretKey": "loyc..."
    },
    "secretAzure": null,
    "protocols": ["s3"]
  }
}
```

### 4. Use it from an application

Continue with [Part 3](#part-3-use-the-bucket-from-an-application), which is the same for both stores. Come back here for the read-only key and the clean up.

### A second, read-only key

The driver takes a parameter `accessPolicy` on the `BucketAccessClass`: `readwrite` (the default), `readonly`, `readwrite-governance-bypass` or `public-read`. A second class and a second access give a viewer that cannot change anything:

```bash
kubectl apply -f manifests/seaweedfs/bucketaccessclass-readonly.yaml
kubectl apply -f manifests/seaweedfs/bucketaccess-readonly.yaml
kubectl apply -f manifests/consumer/consumer-readonly.yaml
kubectl logs job/consumer-readonly -n cosi-demo
```

```text
listed   : ['hello.txt']
read     : written through a COSI bucket
write    : refused, AccessDenied
```

(Run it after Part 3, so the bucket already holds `hello.txt`.) Two accesses on the same claim gave two different keys with two different rights.

## Part 2: Garage, with no official COSI driver

**Garage does not have an official COSI driver.** Its tracker has a feature request for one (issue 834, linked at the end). Without a driver there is nothing that watches a `BucketClaim` and creates a bucket in Garage, so the two-resource experience of Part 1 is not available.

What the application sees does not have to change, though. The script `scripts/garage-bucket.sh` does what a driver would do, with the Garage command line: it creates the bucket and a key, gives the key access to that bucket only, and writes the **same `BucketInfo` Secret**:

```bash
scripts/garage-bucket.sh create photos
kubectl get secret photos-bucket -n cosi-demo
```

```text
secret/photos-bucket created
bucket cosi-demo-photos ready, Secret cosi-demo/photos-bucket created
NAME            TYPE     DATA   AGE
photos-bucket   Opaque   1      0s
```

```bash
kubectl get secret photos-bucket -n cosi-demo -o jsonpath='{.data.BucketInfo}' | base64 -d
```

```text
{
  "metadata": {"name": "bc-cosi-demo-photos"},
  "spec": {
    "bucketName": "cosi-demo-photos",
    "authenticationType": "KEY",
    "secretS3": {
      "endpoint": "http://garage.garage.svc.cluster.local:3900",
      "region": "garage",
      "accessKeyID": "GK4ef2...",
      "accessSecretKey": "..."
    },
    "secretAzure": null,
    "protocols": ["s3"]
  }
}
```

The script is short and readable on purpose: it is the part that a driver replaces. The differences with Part 1 are the ones to keep in mind:

| | SeaweedFS (driver) | Garage (script) |
|---|--------------------|-----------------|
| What the developer applies | `BucketClaim` + `BucketAccess` | Nothing: someone with `kubectl exec` access to Garage runs the script |
| Bucket name | Generated | `<namespace>-<name>` |
| Rights of the key | The class decides (`readwrite`, `readonly`, ...) | Read and write on that bucket, set in the script |
| Delete | Removes the bucket **and its objects** | Refuses while the bucket has objects |
| Maturity | Maintained driver, in the Helm chart | A script of this example |

### Community drivers for Garage

Two community projects exist. **Neither was tested in this example**, so read them as pointers and not as a recommendation:

- [`mpreu/cosi-driver-garage`](https://github.com/mpreu/cosi-driver-garage) is a COSI driver for Garage. Its only release is v0.1.0 (February 2025) and it has had no change since. It talks to the Garage admin API (it needs the admin endpoint and a token) and ships with a COSI sidecar image from 2023. Its cluster role can create, read, update and delete Secrets in every namespace, which COSI drivers need to write credentials, but is broad. Read the manifests before you apply them.
- [`rajsinghtech/garage-operator`](https://github.com/rajsinghtech/garage-operator) is an active operator that manages Garage itself (`GarageCluster`, `GarageBucket`, `GarageKey`) and has an optional COSI driver. It deploys and runs its own Garage and needs Garage v2 or newer, so it replaces the Garage release of Kubewekend instead of working with it.

If you adopt one of them, only the first step of this example changes: the claim and the access become real. The consumer in Part 3 stays as it is.

## Part 3: use the bucket from an application

The consumer is a Job that mounts the Secret at `/data/cosi` and reads `BucketInfo`. It does not name a bucket, an endpoint or a key anywhere in its manifest:

```bash
kubectl apply -f manifests/consumer/consumer.yaml
kubectl wait --for=condition=complete job/consumer -n cosi-demo --timeout=200s
kubectl logs job/consumer -n cosi-demo
```

```yaml
      containers:
        - name: consumer
          image: python:3.13-alpine
          command: ["/bin/sh", "-c", "pip install --quiet --disable-pip-version-check boto3 && python /code/consumer.py"]
          volumeMounts:
            - name: bucket
              mountPath: /data/cosi
              readOnly: true
      volumes:
        - name: bucket
          secret:
            secretName: photos-bucket     # the credentialsSecretName of the BucketAccess
```

SeaweedFS:

```text
bucket   : seaweedfscc1e409a-f8f2-4b63-9a20-46ba6f83cc3b
endpoint : http://seaweedfs-s3.seaweedfs.svc.cluster.local:8333
listed   : ['hello.txt']
read back: written through a COSI bucket
```

Garage (the same Job, the same file, another Secret behind it):

```text
bucket   : cosi-demo-photos
endpoint : http://garage.garage.svc.cluster.local:3900
listed   : ['hello.txt']
read back: written through a COSI bucket
```

That is the point of COSI. The application asks for "the bucket" and finds out where it is and how to log in from the file. Moving from Garage to SeaweedFS (or to a cloud store with its own driver) changes the platform, not the application. The `pip install` at the start keeps the lab short: a real image would have boto3 built in.

## Clean up

Delete in this order: the accesses, then the claim. The controller protects the Secret and the claim with finalizers, so the order matters.

**SeaweedFS:**

```bash
kubectl delete -f manifests/consumer/ --ignore-not-found
kubectl delete -f manifests/seaweedfs/bucketaccess-readonly.yaml -f manifests/seaweedfs/bucketaccess.yaml
kubectl delete -f manifests/seaweedfs/bucketclaim.yaml
kubectl delete -f manifests/seaweedfs/bucketaccessclass-readonly.yaml
```

Deleting the accesses removed their Secrets at once. Deleting the claim then removed the bucket from SeaweedFS **together with `hello.txt`**, because the class has `deletionPolicy: Delete`. In a real cluster, use `deletionPolicy: Retain` on a `BucketClass` for data you care about (the chart creates its class with `Delete`; create your own class with `Retain`).

**Garage:**

```bash
kubectl delete -f manifests/consumer/ --ignore-not-found
scripts/garage-bucket.sh delete photos
```

While the bucket still holds objects the script stops and removes nothing, so empty it first with any S3 client.

Remove the namespace when you are done: `kubectl delete namespace cosi-demo`.

## Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `no matches for kind "BucketAccessClass" in version "objectstorage.k8s.io/v1alpha1"` | The controller is the `v1alpha2` main branch | Install v0.2.2 as shown in [Before you start](#install-the-cosi-controller-at-a-pinned-version) |
| `BucketInfo` has `https://seaweedfs-s3.seaweedfs.svc` and the app cannot connect | `cosi.endpoint` was not set | Set it (Part 1, step 1), then delete and create the `BucketAccess` again |
| A `BucketAccess` stays in `Terminating` | You deleted it while the provisioner Pod was restarting or being replaced. The new sidecar only logs `BucketAccess already exists` and never revokes it | Wait for the provisioner to be ready. If it is stuck, `kubectl patch bucketaccess <name> -n cosi-demo --type=merge -p '{"metadata":{"finalizers":null}}'`. The key it made stays in the store |
| `kubectl delete secret` never returns | The Secret has the finalizer `cosi.objectstorage.k8s.io/secret-protection`: an access still owns it | Delete the `BucketAccess`, not the Secret |
| The provisioner Pod is not `2/2` | The driver or the sidecar cannot start | `kubectl logs -n seaweedfs deploy/seaweedfs-objectstorage-provisioner -c seaweedfs-cosi-driver`, and `-c seaweedfs-cosi-sidecar` |
| `kubectl get bucketclaim` shows only a name and an age | The alpha CRDs have no status columns | Use `-o jsonpath='{.status}'` or `-o yaml` |
| The consumer fails with `AccessDenied` | The key has no right on the bucket (Garage), or it is the read-only key (SeaweedFS) | Garage: `garage bucket info <bucket>`. SeaweedFS: the class parameter `accessPolicy` |
| Garage: `scripts/garage-bucket.sh` cannot read the key | `kubectl exec` cannot reach `garage-0` | Check `GARAGE_NS` and `GARAGE_POD` |

## Learn more

- [COSI documentation](https://container-object-storage-interface.sigs.k8s.io/) and the [project repository](https://github.com/kubernetes-sigs/container-object-storage-interface) (the `release-0.2` branch is `v1alpha1`)
- [KEP-1979: Object Storage Support](https://www.kubernetes.dev/resources/keps/1979/)
- [seaweedfs-cosi-driver](https://github.com/seaweedfs/seaweedfs-cosi-driver)
- [Garage issue 834: COSI driver for Garage](https://git.deuxfleurs.fr/Deuxfleurs/garage/issues/834)
- Next: use the same object store for [PostgreSQL backup and restore](../postgresql-backup-restore/README.md)
