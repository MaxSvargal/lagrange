#!/usr/bin/env bash
#
# Start a throwaway object store from the pin in services.env, for a machine with
# no development stack (`testing/FR-925`). Its credentials are made here, and its
# connection goes to stdout as the LAGRANGE_OBJECTS_* lines the test configuration
# and the test kit read:
#
#   ops/scripts/test-object-store.sh >> "$GITHUB_ENV"
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
image=$(sed -n 's/^LAGRANGE_GARAGE_IMAGE=//p' "$root/services.env")
name="lagrange-test-garage-$$"
bucket=lagrange-test-assets
region=garage
key="GK$(openssl rand -hex 12)"
secret=$(openssl rand -hex 32)
token=$(openssl rand -hex 32)

config=$(mktemp)
chmod 644 "$config"
cat >"$config" <<TOML
metadata_dir = "/var/lib/garage/meta"
data_dir = "/var/lib/garage/data"
db_engine = "sqlite"
replication_factor = 1
rpc_bind_addr = "[::]:3901"
rpc_public_addr = "127.0.0.1:3901"
rpc_secret = "$(openssl rand -hex 32)"
[s3_api]
s3_region = "$region"
api_bind_addr = "[::]:3900"
[admin]
api_bind_addr = "[::]:3903"
admin_token = "$token"
TOML

docker run -d --rm --name "$name" \
  --tmpfs /var/lib/garage \
  -v "$config:/etc/garage.toml:ro" \
  -e "GARAGE_DEFAULT_ACCESS_KEY=$key" \
  -e "GARAGE_DEFAULT_SECRET_KEY=$secret" \
  -e "GARAGE_DEFAULT_BUCKET=$bucket" \
  -p 127.0.0.1:0:3900 \
  -p 127.0.0.1:0:3903 \
  "$image" /garage server --single-node --default-bucket >/dev/null

# Ready once the default bucket exists: the server creates it after it listens.
for _ in $(seq 1 60); do
  if docker exec "$name" /garage bucket info "$bucket" >/dev/null 2>&1; then
    printf 'LAGRANGE_OBJECTS_ENDPOINT=http://%s\n' "$(docker port "$name" 3900/tcp | head -1)"
    printf 'LAGRANGE_OBJECTS_ADMIN_ENDPOINT=http://%s\n' "$(docker port "$name" 3903/tcp | head -1)"
    printf 'LAGRANGE_OBJECTS_ADMIN_TOKEN=%s\n' "$token"
    printf 'LAGRANGE_OBJECTS_BUCKET=%s\n' "$bucket"
    printf 'LAGRANGE_OBJECTS_REGION=%s\n' "$region"
    printf 'LAGRANGE_OBJECTS_ACCESS_KEY_ID=%s\n' "$key"
    printf 'LAGRANGE_OBJECTS_SECRET_ACCESS_KEY=%s\n' "$secret"
    exit 0
  fi
  sleep 1
done

docker logs "$name" >&2
echo "object store $name did not create its bucket in 60s" >&2
exit 1
