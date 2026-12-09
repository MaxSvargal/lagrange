#!/usr/bin/env bash
# Runs inside packages/lagrange_host/priv/molecule/Dockerfile.backups with the package roles mounted at
# /roles: renders the backups role's configuration and scripts, runs them
# against two PostgreSQL 18 clusters and a local Garage with systemctl and
# logger stubbed, and prints one `fact key=value` per finding.
set -euo pipefail

fact() { printf 'fact %s=%s\n' "$1" "$(printf '%s' "$2" | tr '\n' ' ')"; }
sql() { runuser -u postgres -- psql -qtAX -v ON_ERROR_STOP=1 -h /var/run/postgresql -p "$1" -d "$2" -c "$3"; }
scratch_sql() { runuser -u postgres -- psql -qtAX -h "$1" -p "$2" -d "$3" -c "$4"; }
scratch_stop() { runuser -u postgres -- /usr/lib/postgresql/18/bin/pg_ctl -D "$1" -m immediate stop >/dev/null 2>&1 || true; }
garage() { /usr/local/bin/garage -c /etc/garage.toml "$@"; }
# shellcheck source=/dev/null
with_env() { (set -a && . "$1" && set +a && shift && "$@"); }
today() { date -u +%F; }

mkdir -p /stubs /var/lib/demo-backup /etc/demo/secrets /etc/stunnel /etc/pgbackrest /var/lib/demo/tenants /var/lib/shop/tenants
cat >/stubs/systemctl <<'STUB'
#!/bin/sh
echo "$*" >>/tmp/systemctl.calls
case "$1" in
is-active)
  for unit; do :; done
  if grep -qx "$unit" /tmp/active-units 2>/dev/null; then
    [ "$2" = --quiet ] || echo active
  else
    [ "$2" = --quiet ] || echo inactive
    exit 3
  fi ;;
*) exit 0 ;;
esac
STUB
cat >/stubs/logger <<'STUB'
#!/bin/sh
prio=user.notice
while [ $# -gt 1 ]; do
  case "$1" in
  -t) shift 2 ;;
  -p) prio=$2; shift 2 ;;
  *) break ;;
  esac
done
echo "$prio $*" >>/tmp/journal
STUB
chmod +x /stubs/systemctl /stubs/logger
export PATH="/stubs:$PATH"

secret() { (umask 077 && eval "$2" >"/etc/demo/secrets/$1"); }
secret BACKUP_ACCESS_KEY_ID "printf 'GK%s' \"\$(openssl rand -hex 12)\""
secret BACKUP_SECRET_ACCESS_KEY "openssl rand -hex 32 | tr -d '\n'"
for name in PGBACKREST_CIPHER_PASS RESTIC_PASSWORD RCLONE_CRYPT_PASSWORD RCLONE_CRYPT_SALT; do
  secret "$name" "openssl rand -base64 48 | tr -d '\n'"
done
s() { cat "/etc/demo/secrets/$1"; }
platform_key_id="GK$(openssl rand -hex 12)"
platform_key_secret="$(openssl rand -hex 32)"

cat >/etc/garage.toml <<CONF
metadata_dir = "/var/lib/garage/meta"
data_dir = "/var/lib/garage/data"
db_engine = "sqlite"
replication_factor = 1
rpc_bind_addr = "127.0.0.1:3901"
rpc_public_addr = "127.0.0.1:3901"
rpc_secret = "$(openssl rand -hex 32)"
[s3_api]
s3_region = "garage"
api_bind_addr = "127.0.0.1:9000"
CONF
start_garage() {
  /usr/local/bin/garage -c /etc/garage.toml server --single-node >>/tmp/garage.log 2>&1 &
  echo $! >/tmp/garage.pid
  for _ in $(seq 1 120); do
    garage bucket list >/dev/null 2>&1 && return 0
    sleep 0.5
  done
  cat /tmp/garage.log >&2
  return 1
}
stop_garage() {
  garage_pid=$(cat /tmp/garage.pid)
  [ "$garage_pid" -gt 0 ] || return 1
  kill "$garage_pid"
  while kill -0 "$garage_pid" 2>/dev/null; do sleep 0.2; done
}
start_garage
for _ in $(seq 1 60); do garage bucket create demo-backups >/dev/null 2>&1 && break; sleep 0.5; done
garage bucket create demo-assets >/dev/null
garage bucket create shop-assets >/dev/null
garage key import --yes -n demo-backup "$(s BACKUP_ACCESS_KEY_ID)" "$(s BACKUP_SECRET_ACCESS_KEY)" >/dev/null
garage key import --yes -n demo "$platform_key_id" "$platform_key_secret" >/dev/null
garage bucket allow --read --write demo-backups --key demo-backup >/dev/null
garage bucket allow --read demo-assets --key demo-backup >/dev/null
garage bucket allow --read --write demo-assets --key demo >/dev/null
garage bucket allow --read shop-assets --key demo-backup >/dev/null
garage bucket allow --read --write shop-assets --key demo >/dev/null

python3 - <<'PY'
import json, os
names = ["BACKUP_ACCESS_KEY_ID", "BACKUP_SECRET_ACCESS_KEY", "PGBACKREST_CIPHER_PASS", "RESTIC_PASSWORD", "RCLONE_CRYPT_PASSWORD", "RCLONE_CRYPT_SALT"]
values = {n: open(f"/etc/demo/secrets/{n}").read().strip() for n in names}
json.dump({
    "lagrange_backup_secret_values": values,
    "lagrange_db_clusters": [{"name": "platform", "port": 5432, "role": "platform"}, {"name": "tenants", "port": 5433, "role": "tenant"}],
    "lagrange_pg_version": 18,
    "lagrange_db_socket": "/var/run/postgresql",
    "lagrange_secrets_dir": "/etc/demo/secrets",
    "lagrange_backups_enabled": True,
    "lagrange_total_mb": 4096,
    "lagrange_product": "demo",
    "lagrange_host_products": [{"name": "demo"}, {"name": "shop"}],
    "lagrange_backup_object_buckets": ["demo-assets", "shop-assets", "gone-assets"],
}, open("/tmp/vars.json", "w"))
PY
for var in PASSWORD PASSWORD2; do
  name=RCLONE_CRYPT_PASSWORD
  [ "$var" = PASSWORD2 ] && name=RCLONE_CRYPT_SALT
  printf '%s' "$(s $name)" | rclone obscure - >"/tmp/obscured.$var"
done

cat >/tmp/render.py <<'PY'
import itertools, json, re, sys
import jinja2, jinja2.nativetypes, yaml
over = json.load(open("/tmp/vars.json"))
over["lagrange_backup_obscured_password"] = open("/tmp/obscured.PASSWORD").read().strip()
over["lagrange_backup_obscured_salt"] = open("/tmp/obscured.PASSWORD2").read().strip()
env = jinja2.Environment(undefined=jinja2.StrictUndefined, keep_trailing_newline=True, trim_blocks=True)
env.filters["bool"] = lambda v: v if isinstance(v, bool) else str(v).lower() in ("1", "true", "yes", "y", "on")
env.filters["regex_replace"] = lambda v, pattern, replacement="": re.sub(pattern, replacement, v)
env.filters["product"] = itertools.product
native = jinja2.nativetypes.NativeEnvironment(undefined=jinja2.StrictUndefined)
native.filters.update(bool=env.filters["bool"], regex_replace=env.filters["regex_replace"], product=env.filters["product"])
defaults = yaml.safe_load(open("/roles/backups/defaults/main.yml"))
ctx = dict(defaults, **over)
def resolve(v):
    if isinstance(v, str) and "{{" in v:
        value = native.from_string(v).render(ctx)
        return value if isinstance(value, (list, dict)) else env.from_string(v).render(ctx)
    if isinstance(v, list):
        return [resolve(x) for x in v]
    if isinstance(v, dict):
        return {k: resolve(x) for k, x in v.items()}
    return v
for n in range(4):
    for key in defaults:
        if key not in over:
            try:
                ctx[key] = resolve(ctx[key])
            except (TypeError, jinja2.UndefinedError):
                if n == 3:
                    raise
src, dest = sys.argv[1], sys.argv[2]
extra = json.loads(sys.argv[3]) if len(sys.argv) > 3 else {}
open(dest, "w").write(env.from_string(open(src).read()).render(dict(ctx, **extra)))
PY
render() { python3 /tmp/render.py "/roles/$1" "$2" "${3:-}"; chmod "$4" "$2"; }
render_script() { render "backups/templates/product-${1#demo-}.j2" "/usr/local/sbin/$1" '{}' 0755; }

for script in demo-backup-signal demo-wal-archive-check demo-restore demo-restore-drill \
  demo-objects-sync demo-objects-prune demo-files-snapshot demo-files-prune demo-restic-unlock \
  demo-rehearsal-export demo-product-dumps; do
  render_script "$script"
done
install -d -o postgres -g postgres -m 0750 /var/spool/pgbackrest /var/log/pgbackrest
render backups/templates/pgbackrest.conf.j2 /etc/pgbackrest/pgbackrest.conf '{}' 0640
chgrp postgres /etc/pgbackrest/pgbackrest.conf
render backups/templates/rclone.env.j2 /etc/demo/backup-rclone.env '{}' 0600
render backups/templates/restic.env.j2 /etc/demo/backup-restic.env '{}' 0600
render backups/templates/product-backup-tls.conf.j2 /etc/stunnel/demo-backup-tls.conf '{}' 0644
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj /CN=demo-backup-tls \
  -keyout /etc/stunnel/demo-backup-tls.pem -out /etc/stunnel/demo-backup-tls.pem 2>/dev/null
stunnel /etc/stunnel/demo-backup-tls.conf >/tmp/stunnel.log 2>&1 &

for c in platform:5432 tenants:5433; do
  name=${c%%:*} port=${c##*:} role=tenant
  [ "$name" = platform ] && role=platform
  pg_createcluster --port "$port" 18 "$name" >/dev/null
  render databases/templates/cluster.conf.j2 "/etc/postgresql/18/$name/conf.d/10-demo.conf" \
    "{\"lagrange_dbc\": {\"name\": \"$name\", \"port\": $port, \"role\": \"$role\", \"shared_mb\": 128, \"cache_mb\": 256, \"work_mb\": 4, \"max_conn\": 50}}" 0644
  pg_ctlcluster 18 "$name" start
done

for stanza in platform tenants; do
  out=$(runuser -u postgres -- pgbackrest --stanza=$stanza --log-level-console=info stanza-create 2>&1) || true
  fact "stanza_created_$stanza" "$(grep -c 'completed successfully' <<<"$out" || true)"
  out=$(runuser -u postgres -- pgbackrest --stanza=$stanza --log-level-console=info stanza-create 2>&1) || true
  fact "stanza_again_$stanza" "$(grep -c 'already exists' <<<"$out" || true)"
  rc=0
  out=$(runuser -u postgres -- pgbackrest --stanza=$stanza --archive-timeout=60 check 2>&1) || rc=$?
  fact "check_$stanza" "$rc"
  [ "$rc" = 0 ] || echo "$out" >&2
done

sql 5432 postgres "CREATE DATABASE demo"
sql 5432 demo "CREATE TABLE consumption_records (id bigserial PRIMARY KEY, amount int NOT NULL, inserted_at timestamptz NOT NULL DEFAULT now())"
sql 5432 demo "CREATE TABLE notes (id bigserial PRIMARY KEY, body text)"
sql 5432 demo "INSERT INTO consumption_records (amount, inserted_at) SELECT g, now() - interval '1 hour' FROM generate_series(1, 200) g"
sql 5432 demo "INSERT INTO notes (body) SELECT 'note ' || g FROM generate_series(1, 100) g"
for product in demo shop; do
  sql 5432 postgres "CREATE DATABASE ${product}_prod"
  sql 5432 "${product}_prod" "CREATE TABLE notes (id bigserial PRIMARY KEY, body text); INSERT INTO notes (body) VALUES ('${product}-row')"
done
sql 5433 postgres "CREATE ROLE sandbox_a LOGIN"
sql 5433 postgres "CREATE DATABASE sandbox_a OWNER sandbox_a"
sql 5433 sandbox_a "CREATE TABLE items (id bigserial PRIMARY KEY, label text)"

rc=0
for stanza in platform tenants; do
  runuser -u postgres -- pgbackrest --stanza=$stanza --type=full backup || rc=$?
done
fact full_backups "$rc"

dumps=/var/lib/demo-backup/dumps
listing() { find "$dumps" -name '*.dump' -printf '%f ' | tr ' ' '\n' | sort | tr '\n' ' '; }
rc=0
demo-product-dumps >/dev/null 2>&1 || rc=$?
fact dumps_exit "$rc"
fact dumps_files "$(listing)"
fact dumps_restorable "$(runuser -u postgres -- pg_restore --list "$dumps/shop_prod.dump" | grep -c 'TABLE DATA public notes')"
rm -f "$dumps"/*.dump
sql 5432 postgres "ALTER DATABASE shop_prod ALLOW_CONNECTIONS false"
rc=0
demo-product-dumps >/dev/null 2>&1 || rc=$?
fact dumps_broken_exit "$rc"
fact dumps_broken_files "$(listing)"
rm -f "$dumps"/*.dump
rc=0
demo-product-dumps demo >/dev/null 2>&1 || rc=$?
fact dumps_one_exit "$rc"
fact dumps_one_files "$(listing)"
demo-backup-signal fail-product-dumps
fact dumps_signal "$(tail -n 1 /tmp/journal)"
sql 5432 postgres "ALTER DATABASE shop_prod ALLOW_CONNECTIONS true"

sql 5433 sandbox_a "INSERT INTO items (label) VALUES ('keep-me-row-marker')"
sleep 2
moment=$(sql 5433 postgres "SELECT now()")
sleep 2
sql 5433 sandbox_a "DELETE FROM items WHERE label = 'keep-me-row-marker'"
runuser -u postgres -- pgbackrest --stanza=tenants check >/dev/null
rc=0
demo-restore cluster tenants --time "$moment" --into /var/tmp/pitr --port 5498 || rc=$?
fact pitr_exit "$rc"
fact pitr_row "$(scratch_sql /var/tmp/pitr 5498 sandbox_a "SELECT count(*) FROM items WHERE label = 'keep-me-row-marker'")"
fact pitr_archive_mode "$(scratch_sql /var/tmp/pitr 5498 postgres 'SHOW archive_mode')"
scratch_stop /var/tmp/pitr

echo demo.service >/tmp/active-units
rc=0
out=$(demo-restore files --in-place 2>&1) || rc=$?
fact refusal_files_exit "$rc"
fact refusal_files "$out"
rc=0
out=$(demo-restore cluster tenants --in-place 2>&1) || rc=$?
fact refusal_cluster_exit "$rc"
fact refusal_cluster "$out"
echo shop@b.service >/tmp/active-units
rc=0
out=$(demo-restore files --in-place 2>&1) || rc=$?
fact refusal_slot_exit "$rc"
fact refusal_slot "$out"
rm -f /tmp/active-units

export RCLONE_CONFIG_PLATFORM_TYPE=s3 RCLONE_CONFIG_PLATFORM_PROVIDER=Other \
  RCLONE_CONFIG_PLATFORM_ENDPOINT=http://127.0.0.1:9000 RCLONE_CONFIG_PLATFORM_REGION=garage \
  RCLONE_CONFIG_PLATFORM_ACCESS_KEY_ID="$platform_key_id" RCLONE_CONFIG_PLATFORM_SECRET_ACCESS_KEY="$platform_key_secret"
asset_marker="asset-bytes-marker-$(openssl rand -hex 8)"
printf '%s\n' "$asset_marker" >/tmp/asset.bin
rclone copyto --config /dev/null /tmp/asset.bin platform:demo-assets/t1/asset.bin
rclone copyto --config /dev/null /tmp/asset.bin platform:shop-assets/t1/shop.bin
rc=0
out=$(with_env /etc/demo/backup-rclone.env demo-objects-sync 2>&1) || rc=$?
fact objects_sync_skipped "$(grep -c 'no bucket gone-assets, skipped' <<<"$out" || true)"
fact objects_every_product "$(with_env /etc/demo/backup-rclone.env rclone lsf -R --files-only crypt:objects-shop-assets)"
rclone deletefile --config /dev/null platform:demo-assets/t1/asset.bin
with_env /etc/demo/backup-rclone.env demo-objects-sync || rc=$?
fact objects_sync_exit "$rc"
LAGRANGE_BACKUP_NOW="$(date -u -d '+30 days' +%F)" with_env /etc/demo/backup-rclone.env demo-objects-prune
rc=0
demo-restore objects --at "$(today)" --to /var/tmp/objects || rc=$?
fact objects_restore_exit "$rc"
fact objects_recovered "$(cmp -s /tmp/asset.bin /var/tmp/objects/t1/asset.bin && echo 1 || echo 0)"
LAGRANGE_BACKUP_NOW="$(date -u -d '+36 days' +%F)" with_env /etc/demo/backup-rclone.env demo-objects-prune
fact objects_history_after_retention "$(with_env /etc/demo/backup-rclone.env rclone lsf -R --files-only crypt:objects-history | wc -l | tr -d ' ')"

workspace=/var/lib/demo/tenants/t1/p1
workspace_marker="workspace-file-marker-$(openssl rand -hex 8)"
mkdir -p "$workspace"
git -C "$workspace" init -q
printf '%s\n' "$workspace_marker" >"$workspace/README"
git -C "$workspace" add README
git -C "$workspace" -c user.email=t@t -c user.name=t commit -q -m one
head=$(git -C "$workspace" rev-parse HEAD)
with_env /etc/demo/backup-restic.env restic init >/dev/null
rc=0
with_env /etc/demo/backup-restic.env demo-files-snapshot >/dev/null || rc=$?
fact files_snapshot_exit "$rc"
mv "$workspace" /tmp/p1-live
rc=0
demo-restore files --to /var/tmp/files >/dev/null || rc=$?
fact files_restore_exit "$rc"
rc=0
git -c safe.directory='*' -C "/var/tmp/files$workspace" fsck --full >/dev/null 2>&1 || rc=$?
fact files_fsck "$rc"
fact files_head "$([ "$(git -c safe.directory='*' -C "/var/tmp/files$workspace" rev-parse HEAD)" = "$head" ] && echo 1 || echo 0)"
mv /tmp/p1-live "$workspace"

mkdir -p /tmp/raw
with_env /etc/demo/backup-rclone.env rclone copy garage:demo-backups /tmp/raw
fact raw_files "$(find /tmp/raw -type f | wc -l | tr -d ' ')"
fact plaintext_hits "$(grep -r -l -a -e keep-me-row-marker -e "$asset_marker" -e "$workspace_marker" -e 'note 42' /tmp/raw | wc -l | tr -d ' ')"

(
  while :; do
    sql 5432 demo "INSERT INTO consumption_records (amount) VALUES (1); INSERT INTO notes (body) VALUES ('load')" || true
    sql 5433 sandbox_a "INSERT INTO items (label) VALUES ('load')" || true
    sleep 0.1
  done
) &
load=$!
rc=0
out=$(demo-restore-drill 2>&1) || rc=$?
if [ "$load" -gt 0 ]; then kill "$load"; fi
wait "$load" 2>/dev/null || true
fact drill_exit "$rc"
fact drill_out "$out"
fact drill_last "$(cat /var/lib/demo/drill/last.json 2>/dev/null)"
fact drill_left_running "$(pgrep -fc 'postgres -D /var/lib/demo/drill' || true)"
timelines=0
for stanza in platform tenants; do
  n=$(with_env /etc/demo/backup-rclone.env rclone lsf "garage:demo-backups/pgbackrest/archive/$stanza/18-1/" | grep -vc '^00000001' || true)
  timelines=$((timelines + n))
done
fact archive_foreign_timelines "$timelines"

export LAGRANGE_DRILL_STATS_FLUSH_SECONDS=1
hook="DO \$\$ BEGIN IF to_regclass('public.consumption_records') IS NOT NULL THEN UPDATE consumption_records SET amount = amount + 1 WHERE id = 1; END IF; END \$\$"
rc=0
out=$(LAGRANGE_DRILL_HOOK_SQL="$hook" demo-restore-drill 2>&1) || rc=$?
fact drill_modified_exit "$rc"
fact drill_modified "$out"
demo-backup-signal fail-restore-drill
fact drill_signal "$(tail -n 1 /tmp/journal)"

hook="DO \$\$ BEGIN IF to_regclass('public.consumption_records') IS NOT NULL THEN DELETE FROM consumption_records WHERE id = 2; END IF; END \$\$"
rc=0
out=$(LAGRANGE_DRILL_HOOK_SQL="$hook" demo-restore-drill 2>&1) || rc=$?
fact drill_deleted_exit "$rc"
fact drill_deleted "$out"

rc=0
out=$(LAGRANGE_DRILL_DIR=/drill-small demo-restore-drill 2>&1) || rc=$?
fact drill_small_exit "$rc"
fact drill_small "$out"
fact production_answers "$(sql 5432 postgres 'SELECT 1')$(sql 5433 postgres 'SELECT 1')"

rc=0
runuser -u postgres -- pgbackrest --stanza=tenants --type=full backup || rc=$?
sql 5433 sandbox_a "INSERT INTO items (label) SELECT 'after-full' FROM generate_series(1, 1000)"
runuser -u postgres -- pgbackrest --stanza=tenants check >/dev/null || rc=$?
sql 5433 sandbox_a "INSERT INTO items (label) VALUES ('after-hole')"
runuser -u postgres -- pgbackrest --stanza=tenants check >/dev/null || rc=$?
fact hole_setup "$rc"
stop=$(runuser -u postgres -- pgbackrest --stanza=tenants info --output=json | python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["backup"][-1]["archive"]["stop"])')
dir=garage:demo-backups/pgbackrest/archive/tenants/18-1/0000000100000000
segment=$(with_env /etc/demo/backup-rclone.env rclone lsf "$dir/" | sort | awk -v s="$stop" 'length($0) > 24 && substr($0, 1, 24) > s { print; exit }')
fact hole_segment "${segment:0:24}"
with_env /etc/demo/backup-rclone.env rclone deletefile "$dir/$segment"
rm -rf /var/spool/pgbackrest/archive/tenants/in
rc=0
out=$(demo-restore-drill 2>&1) || rc=$?
fact drill_hole_exit "$rc"
fact drill_hole "$out"

stop_garage
fact "done" 1
