#!/usr/bin/env bash
# Garage has no official COSI driver, so this script does by hand what a driver does:
#   create: a bucket + a key in Garage, and a Secret named <name>-bucket with the same BucketInfo
#           file that a COSI driver writes. A pod that mounts this Secret cannot tell the difference.
#   delete: the Secret, the key and the bucket (Garage refuses to delete a bucket that still has objects).
#
# usage: scripts/garage-bucket.sh create|delete <name> [namespace]
#   <name>       the "claim" name, for example: photos   (bucket = <namespace>-<name>, Secret = <name>-bucket)
#   [namespace]  where the Secret goes (default: cosi-demo)
#
# Optional environment: GARAGE_NS (default garage), GARAGE_POD (garage-0), GARAGE_REGION (garage),
#                       GARAGE_ENDPOINT (http://garage.garage.svc.cluster.local:3900)
set -euo pipefail

ACTION=${1:?usage: $0 create|delete <name> [namespace]}
NAME=${2:?usage: $0 create|delete <name> [namespace]}
NS=${3:-cosi-demo}
GARAGE_NS=${GARAGE_NS:-garage}
GARAGE_POD=${GARAGE_POD:-garage-0}
REGION=${GARAGE_REGION:-garage}
ENDPOINT=${GARAGE_ENDPOINT:-http://garage.garage.svc.cluster.local:3900}
BUCKET="${NS}-${NAME}"
SECRET="${NAME}-bucket"

garage() { kubectl exec -n "$GARAGE_NS" "$GARAGE_POD" -c garage -- /garage "$@" 2>/dev/null; }

case "$ACTION" in
  create)
    garage bucket create "$BUCKET" >/dev/null
    KEY_OUT=$(garage key create "$BUCKET")
    KEY_ID=$(printf '%s\n' "$KEY_OUT" | awk '/^Key ID:/ {print $3}')
    KEY_SECRET=$(printf '%s\n' "$KEY_OUT" | awk '/^Secret key:/ {print $3}')
    [ -n "$KEY_ID" ] && [ -n "$KEY_SECRET" ] || { echo "could not read the key from Garage" >&2; exit 1; }
    garage bucket allow "$BUCKET" --read --write --key "$BUCKET" >/dev/null
    # The same JSON a COSI driver writes (see the README of this example).
    python3 -I -c '
import json, sys
bucket, endpoint, region, key_id, key_secret = sys.argv[1:6]
print(json.dumps({
    "metadata": {"name": "bc-" + bucket},
    "spec": {
        "bucketName": bucket,
        "authenticationType": "KEY",
        "secretS3": {"endpoint": endpoint, "region": region, "accessKeyID": key_id, "accessSecretKey": key_secret},
        "secretAzure": None,
        "protocols": ["s3"],
    },
}, indent=2))' "$BUCKET" "$ENDPOINT" "$REGION" "$KEY_ID" "$KEY_SECRET" \
      | kubectl create secret generic "$SECRET" -n "$NS" --from-file=BucketInfo=/dev/stdin
    echo "bucket $BUCKET ready, Secret $NS/$SECRET created"
    ;;
  delete)
    # The bucket goes first: if it still holds objects, nothing else is touched.
    garage bucket delete --yes "$BUCKET" >/dev/null \
      || { echo "bucket $BUCKET was not deleted: it still holds objects (empty it first). Nothing was removed." >&2; exit 1; }
    garage key delete --yes "$BUCKET" >/dev/null || true
    kubectl delete secret "$SECRET" -n "$NS" --ignore-not-found
    echo "bucket $BUCKET, its key and the Secret are deleted"
    ;;
  *)
    echo "usage: $0 create|delete <name> [namespace]" >&2; exit 2
    ;;
esac
