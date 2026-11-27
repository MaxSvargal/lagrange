#!/usr/bin/env bash
# Write cost of the tenant-level metrics table in N project databases
# (`measure-product-and-tenant-outcomes` task 2.1).
#   ops/scripts/tenant-metrics-write-cost.sh DATABASES EVENTS_PER_DB [JOBS]
# Creates and drops only databases named core1124_mtr_<n>. PGHOST, PGUSER and
# PGPASSWORD choose the server. Over 20 databases it asks for MTR_LARGE=1.
set -euo pipefail

count=${1:?databases}
events=${2:?events per database}
jobs=${3:-4}
prefix=core1124_mtr_
sql() { psql -X -q -v ON_ERROR_STOP=1 -At "$@"; }

if [ "$count" -gt 20 ] && [ "${MTR_LARGE:-}" != 1 ]; then
  echo "more than 20 databases needs MTR_LARGE=1" >&2
  exit 2
fi

drop_all() {
  for i in $(seq 1 "$count"); do sql -d postgres -c "DROP DATABASE IF EXISTS ${prefix}${i} WITH (FORCE)" 2>/dev/null || true; done
}
trap drop_all EXIT
drop_all

schema="
CREATE TABLE metric_events (
  id uuid NOT NULL DEFAULT gen_random_uuid(), kind text NOT NULL, path text NOT NULL,
  referrer text, utm_source text, device text NOT NULL, country text,
  visitor bytea NOT NULL, occurred_at timestamptz NOT NULL) PARTITION BY RANGE (occurred_at);
CREATE TABLE metric_events_today PARTITION OF metric_events
  FOR VALUES FROM (date_trunc('day', now())) TO (date_trunc('day', now()) + interval '1 day');
CREATE INDEX ON metric_events (occurred_at, kind);
CREATE TABLE metric_daily (day date, kind text, path text, device text, country text,
  views bigint NOT NULL, visitors bigint NOT NULL, PRIMARY KEY (day, kind, path, device, country));"

# shellcheck disable=SC2089
row="SELECT 'view', '/p/' || (random()*50)::int, 'ref.example', 'src', 'mobile', 'AM',
  sha256((random()*1000)::int::text::bytea), date_trunc('day', now()) + (g || ' ms')::interval"
cols="metric_events (kind, path, referrer, utm_source, device, country, visitor, occurred_at)"
rollup="INSERT INTO metric_daily SELECT occurred_at::date, kind, path, device, country, count(*),
  count(DISTINCT visitor) FROM metric_events GROUP BY 1,2,3,4,5"
# shellcheck disable=SC2090
export cols row rollup events prefix

t0=$(date +%s.%N)
for i in $(seq 1 "$count"); do sql -d postgres -c "CREATE DATABASE ${prefix}${i}"; sql -d "${prefix}${i}" -c "$schema"; done
t1=$(date +%s.%N)

work() {
  db="${prefix}$1"
  # One row per statement and per commit, as a request that is not batched writes.
  { for _ in $(seq 1 "$events"); do echo "INSERT INTO $cols ${row/g ||/(random()*80000000)::int ||};"; done; } |
    psql -X -q -v ON_ERROR_STOP=1 -d "$db"
}
export -f work
seq 1 "$count" | xargs -P "$jobs" -I{} bash -c 'work {}'
t2=$(date +%s.%N)

batch() { psql -X -q -v ON_ERROR_STOP=1 -d "${prefix}$1" -c "INSERT INTO $cols $row FROM generate_series(1, $events) g"; }
export -f batch
seq 1 "$count" | xargs -P "$jobs" -I{} bash -c 'batch {}'
t3=$(date +%s.%N)

roll() { psql -X -q -v ON_ERROR_STOP=1 -d "${prefix}$1" -c "$rollup"; }
export -f roll
seq 1 "$count" | xargs -P "$jobs" -I{} bash -c 'roll {}'
t4=$(date +%s.%N)

bytes=$(sql -d "${prefix}1" -c "SELECT pg_total_relation_size('metric_events_today') / (SELECT count(*) FROM metric_events)")
size=$(sql -d "${prefix}1" -c "SELECT pg_database_size(current_database()) / 1024 / 1024")
awk -v c="$count" -v e="$events" -v j="$jobs" -v a="$t0" -v b="$t1" -v d="$t2" -v f="$t3" -v g="$t4" \
  -v by="$bytes" -v sz="$size" -v ld="$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || uptime)" 'BEGIN {
  printf "databases=%d events=%d jobs=%d load=%s\n", c, e, j, ld
  printf "create_s_per_db=%.2f\n", (b-a)/c
  printf "single_rows_per_s=%.0f ms_per_row_per_job=%.2f\n", c*e/(d-b), 1000*j*(d-b)/(c*e)
  printf "batch_rows_per_s=%.0f\n", c*e/(f-d)
  printf "rollup_ms_per_db=%.1f\n", 1000*j*(g-f)/c
  printf "bytes_per_row_with_indexes=%d database_mb=%d\n", by, sz }'
