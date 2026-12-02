rc=0
check_out="$(/opt/host/pg-upgrade.sh 2>&1)" || rc=$?
printf '%s\n' "$check_out"
rm -f /etc/lagrange/host.json
fact check_exit "$rc"
#!/usr/bin/env bash
# Runs inside packages/lagrange_host/priv/molecule/Dockerfile.pg-upgrade: builds the host's two 17 clusters
# with data, `vector` and `citext`, installs the release mounted at /release as
# /opt/demo/deployed/current, runs packages/lagrange_host/priv/bin/pg-upgrade.sh (mounted at
# /ops) without and with --apply, then again, then once more on a database
# with an outdated extension, and prints one `fact key=value` per finding. The
# script's converge runs the release's playbook through the real ansible-playbook
# in --check mode.
set -euo pipefail

sql() { runuser -u postgres -- psql -qtAX -h /var/run/postgresql -p "$1" -d "$2" -c "$3"; }
fact() { printf 'fact %s=%s\n' "$1" "$2"; }
clusters() { pg_lsclusters -h | awk '{print $1 "/" $2 ":" $3 ":" $4}' | sort | paste -sd, -; }
current() { sql "$1" "$2" "SELECT e.extversion = a.default_version FROM pg_extension e JOIN pg_available_extensions a ON a.name = e.extname WHERE e.extname = '$3'"; }
installed() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -c 'install ok installed' || true; }
dumps() { find /var/backups/lagrange/postgres -name '*.sql.gz' 2>/dev/null | sort; }

pg_dropcluster --stop 17 main 2>/dev/null || true
pg_createcluster --port 5432 17 platform >/dev/null
pg_createcluster --port 5433 17 tenants >/dev/null
pg_ctlcluster 17 platform start
pg_ctlcluster 17 tenants start

sql 5432 postgres "CREATE DATABASE demo_prod"
sql 5432 demo_prod "CREATE TABLE t (id int); INSERT INTO t SELECT generate_series(1, 1000)"
sql 5432 demo_prod "CREATE EXTENSION citext"
sql 5433 template1 "CREATE EXTENSION vector"
sql 5433 postgres "CREATE DATABASE sandbox_a"
sql 5433 sandbox_a "CREATE TABLE e (id int, v vector(3)); INSERT INTO e VALUES (1, '[1,2,3]')"

useradd --system --no-create-home --shell /usr/sbin/nologin demo
mkdir -p /opt/host /opt/demo/deployed
cp /ops/pg-upgrade.sh /opt/host/
cp -R --preserve=timestamps,links /release /opt/demo/deployed/current
cat >/usr/local/bin/ansible-playbook <<'WRAP'
#!/bin/sh
case " $* " in *" --list-hosts "*) exec /opt/ansible/bin/ansible-playbook "$@" ;; esac
echo "$*" >>/tmp/provision.calls
/opt/ansible/bin/ansible-playbook --check "$@" >>/tmp/provision.log 2>&1
WRAP
chmod +x /opt/host/pg-upgrade.sh /usr/local/bin/ansible-playbook
mkdir -p /etc/lagrange
printf %s '{"host":"box","contract":2,"tenants":{"demo":{"index":0},"shop":{"index":1,"slots":{"a":{},"b":{}}}}}' >/etc/lagrange/host.json
export LAGRANGE_PLAYBOOK=/opt/demo/deployed/current/ops/ansible/site.yml
[ -f "$LAGRANGE_PLAYBOOK" ] || { echo "no playbook at $LAGRANGE_PLAYBOOK in /release" >&2; exit 1; }

rc=0
check_out="$(/opt/host/pg-upgrade.sh 2>&1)" || rc=$?
printf '%s\n' "$check_out"
rm -f /etc/lagrange/host.json
fact check_exit "$rc"
fact restart_order "$(sed -n 's/^pg-upgrade: restart order: //p' <<<"$check_out")"
fact check_clusters "$(clusters)"
fact check_dumps "$(dumps | wc -l | tr -d ' ')"

rc=0
/opt/host/pg-upgrade.sh --apply || rc=$?
fact apply_exit "$rc"
fact apply_clusters "$(clusters)"
fact platform_rows "$(sql 5432 demo_prod 'SELECT count(*) FROM t')"
fact sandbox_vector "$(sql 5433 sandbox_a 'SELECT v::text FROM e')"
sql 5433 postgres "CREATE DATABASE sandbox_b"
fact new_database_vector "$(sql 5433 sandbox_b "SELECT count(*) FROM pg_extension WHERE extname = 'vector'")"
readable=0
for f in $(dumps); do
	gzip -t "$f" && grep -q 'PostgreSQL database cluster dump complete' <<<"$(zcat "$f")" && readable=$((readable + 1))
done
fact apply_dumps "$(dumps | wc -l | tr -d ' ')"
fact readable_dumps "$readable"
fact provision "$(cat /tmp/provision.calls 2>/dev/null)"
fact provision_hosts "$(grep -cE '^[^ ]+ +: ok=' /tmp/provision.log 2>/dev/null || true)"
fact provision_pin_errors "$(grep 'services.env' /tmp/provision.log 2>/dev/null | grep -vc 'notice:' || true)"
fact old_server_package "$(installed postgresql-17)"
fact old_client_package "$(installed postgresql-client-17)"
fact platform_citext_current "$(current 5432 demo_prod citext)"

rc=0
out="$(/opt/host/pg-upgrade.sh --apply 2>&1)" || rc=$?
fact rerun_exit "$rc"
fact rerun_nothing "$(grep -c 'nothing to do' <<<"$out" || true)"
fact rerun_dumps "$(dumps | wc -l | tr -d ' ')"
fact rerun_provision "$(wc -l </tmp/provision.calls | tr -d ' ')"

sql 5433 postgres "CREATE DATABASE sandbox_c"
sql 5433 sandbox_c "CREATE EXTENSION citext VERSION '1.6'"
rc=0
out="$(/opt/host/pg-upgrade.sh --apply 2>&1)" || rc=$?
fact converge_exit "$rc"
fact converge_citext_current "$(current 5433 sandbox_c citext)"
fact converge_dumps "$(dumps | wc -l | tr -d ' ')"
fact converge_provision "$(wc -l </tmp/provision.calls | tr -d ' ')"
sed 's/^/provision| /' /tmp/provision.log 2>/dev/null || true
