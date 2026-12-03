#!/usr/bin/env bash
# Upgrade the host's PostgreSQL clusters to a new major, in place.
# deployment/FR-031.
#
# Without --apply it checks that the upgrade can go ahead and changes nothing.
# With --apply, for each of `tenants` then `platform` not yet on the target
# major, it:
#
#   1. stops both release slots and pgbouncer.service,
#   2. dumps the cluster to /var/backups/lagrange/postgres,
#   3. runs `pg_upgradecluster --link` (same name, same port), and drops the
#      old cluster, which `--link` leaves unstartable,
#
# then converges the host with the Ansible playbook, updates every extension to the
# new major's default version, starts what it stopped, checks health and
# purges the old major's packages. On a host already on the target major it
# only updates outdated extensions and purges leftover packages, with no dump
# and no stop; when there is neither, it changes nothing. A failed run stops
# where it failed and names the dumps; running it again resumes with the
# clusters still on the old major.
#
# Usage, from the workstation:
#
#     mix host.pg_upgrade [--to 18] [--apply]
#
# On the host, as root:
#
#     packages/lagrange_host/priv/bin/pg-upgrade.sh --playbook PATH [--limit HOST] [--to 18] [--apply]
#
# The converge runs the playbook from its own directory, so its ansible.cfg
# names the inventory and the roles, on this host over a local connection,
# limited to HOST (default: the platform group, which must hold one host).
#
# Pushed from the workstation without --playbook, it reads `release` and
# `playbook` from the product's ops/host.exs under --root DIR (or
# $LAGRANGE_PRODUCT_ROOT, or the git checkout holding the working directory).
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

TO=18
APPLY=0
PUSH_TARGET=""
ROOT="${LAGRANGE_PRODUCT_ROOT:-}"
PLAYBOOK="${LAGRANGE_PLAYBOOK:-}"
LIMIT=""
CLUSTERS=(tenants platform)
BACKUP_DIR=/var/backups/lagrange/postgres

while [ $# -gt 0 ]; do
	case "$1" in
	--to)
		shift
		TO="${1:-}"
		;;
	--to=*) TO="${1#--to=}" ;;
	--apply) APPLY=1 ;;
	--playbook)
		shift
		PLAYBOOK="${1:-}"
		;;
	--playbook=*) PLAYBOOK="${1#--playbook=}" ;;
	--limit)
		shift
		LIMIT="${1:-}"
		;;
	--limit=*) LIMIT="${1#--limit=}" ;;
	--root)
		shift
		ROOT="${1:-}"
		;;
	--root=*) ROOT="${1#--root=}" ;;
	--push)
		shift
		PUSH_TARGET="${1:-}"
		;;
	--push=*) PUSH_TARGET="${1#--push=}" ;;
	-h | --help)
		sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
		exit 0
		;;
	*)
		printf 'pg-upgrade.sh: unknown argument: %s\n' "$1" >&2
		exit 2
		;;
	esac
	shift
done

say() { printf 'pg-upgrade: %s\n' "$*"; }
die() {
	printf 'pg-upgrade: %s\n' "$*" >&2
	exit 1
}

case "$TO" in
'' | *[!0-9]*) die "--to takes a major version, not '$TO'" ;;
esac

if [ -n "$PUSH_TARGET" ]; then
	if [ -z "$PLAYBOOK" ]; then
		ROOT="${ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
		host_exs="$ROOT/ops/host.exs"
		[ -f "$host_exs" ] || die "no $host_exs; pass --root DIR or --playbook PATH"
		release="$(sed -n 's/.*release: *"\([^"]*\)".*/\1/p' "$host_exs" | head -n 1)"
		[ -n "$release" ] || die "$host_exs names no release"
		playbook="$(sed -n 's/.*playbook: *"\([^"]*\)".*/\1/p' "$host_exs" | head -n 1)"
		PLAYBOOK="/opt/$release/deployed/current/${playbook:-ops/ansible/site.yml}"
	fi
	remote="$(ssh "$PUSH_TARGET" mktemp -d)"
	scp -q "$SCRIPT_DIR/pg-upgrade.sh" "$PUSH_TARGET:$remote/"
	args=(--to "$TO" --playbook "$PLAYBOOK")
	[ -z "$LIMIT" ] || args+=(--limit "$LIMIT")
	[ "$APPLY" = 1 ] && args+=(--apply)
	rc=0
	ssh -o ServerAliveInterval=30 "$PUSH_TARGET" sudo -n bash "$remote/pg-upgrade.sh" "${args[@]}" || rc=$?
	ssh "$PUSH_TARGET" rm -rf -- "$remote" || true
	exit "$rc"
fi

[ -n "$PLAYBOOK" ] || die "no --playbook given"
[ -f "$PLAYBOOK" ] || die "no playbook at $PLAYBOOK; pass --playbook PATH to the installed site.yml"
[ "$(id -u)" -eq 0 ] || die "must run as root (use sudo)"
PRODUCT="${LAGRANGE_PRODUCT:-$(sed -n 's#^/opt/\([^/]*\)/.*#\1#p' <<<"$PLAYBOOK")}"
[ -n "$PRODUCT" ] || die "set LAGRANGE_PRODUCT: $PLAYBOOK is not under /opt/<product>/"
STOPPED_UNITS=("$PRODUCT@a.service" "$PRODUCT@b.service" pgbouncer.service)
LEDGER="${LAGRANGE_HOST_LEDGER:-/etc/lagrange/host.json}"
# The other products the ledger holds keep serving; a slot that fell over while the cluster was down starts again.
GUEST_UNITS=()
while IFS= read -r unit; do
	GUEST_UNITS+=("$unit")
done < <(
	[ -r "$LEDGER" ] && jq -r --arg p "$PRODUCT" '
		(.tenants // {}) | to_entries[] | select(.key != $p)
		| .key as $g | ((.value.slots // {"a": {}, "b": {}}) | keys[] | "\($g)@\(.).service"), "\($g)-ready.service"
	' "$LEDGER" 2>/dev/null
)
RESTART_ORDER=(pgbouncer.service "$PRODUCT@a.service" "$PRODUCT@b.service" "$PRODUCT-ready.service" ${GUEST_UNITS[@]+"${GUEST_UNITS[@]}"} caddy.service)
command -v pg_lsclusters >/dev/null 2>&1 || die "postgresql-common is not installed"
LIMIT="${LIMIT:-platform}"
RELEASE_DIR="$(sed -n 's#^\(/opt/[^/]*/deployed/[^/]*\)/.*#\1#p' <<<"$PLAYBOOK")"
RELEASE_DIR="${RELEASE_DIR:-$(cd -- "$(dirname -- "$PLAYBOOK")/../.." && pwd)}"

provision() {
	(cd -- "$(dirname -- "$PLAYBOOK")" &&
		LAGRANGE_PRODUCT="$PRODUCT" LAGRANGE_REPO_ROOT="$RELEASE_DIR" \
			ansible-playbook --limit "$LIMIT" --connection=local "$(basename -- "$PLAYBOOK")" "$@")
}

clusters() { pg_lsclusters -h 2>/dev/null || true; }

port_of() {
	case "$1" in
	platform) printf '5432' ;;
	tenants) printf '5433' ;;
	esac
}

versions_of() {
	awk -v n="$1" '$2 == n {print $1}' <<<"$(clusters)"
}

field() {
	awk -v v="$1" -v n="$2" -v f="$3" '$1 == v && $2 == n {print $f}' <<<"$(clusters)"
}

old_versions_of() {
	local v
	for v in $(versions_of "$1"); do
		[ "$v" -lt "$TO" ] && printf '%s\n' "$v"
	done
	return 0
}

pkg_installed() {
	grep -Fq 'install ok installed' <<<"$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null || true)"
}

unit_known() {
	command -v systemctl >/dev/null 2>&1 && systemctl cat "$1" >/dev/null 2>&1
}

psql_on() {
	local port="$1" db="$2" sql="$3"
	runuser -u postgres -- psql -qtAX -h /var/run/postgresql -p "$port" -d "$db" -c "$sql"
}

outdated_extensions() {
	local name port db
	for name in "${CLUSTERS[@]}"; do
		port="$(port_of "$name")"
		for db in $(psql_on "$port" postgres "SELECT datname FROM pg_database WHERE datallowconn"); do
			psql_on "$port" "$db" "SELECT '$name/$db/' || e.extname FROM pg_extension e
				JOIN pg_available_extensions a ON a.name = e.extname
				WHERE e.extversion IS DISTINCT FROM a.default_version"
		done
	done
}

update_extensions() {
	local c name db ext port
	for c in "$@"; do
		name="${c%%/*}" ext="${c##*/}"
		db="${c#*/}" db="${db%/*}"
		port="$(port_of "$name")"
		psql_on "$port" "$db" "ALTER EXTENSION \"$ext\" UPDATE"
		say "$ext in $name/$db is $(psql_on "$port" "$db" "SELECT extversion FROM pg_extension WHERE extname = '$ext'")"
	done
}

stale_packages() {
	local pkg v
	while read -r pkg; do
		v="${pkg#postgresql-}"
		v="${v#client-}"
		v="${v%%-*}"
		[ "$v" -lt "$TO" ] || continue
		[ -z "$(awk -v v="$v" '$1 == v' <<<"$(clusters)")" ] || continue
		printf '%s\n' "$pkg"
	done <<<"$(dpkg-query -W -f='${Package} ${Status}\n' 2>/dev/null |
		awk '$NF == "installed" && $1 ~ /^postgresql-(client-)?[0-9]+(-|$)/ {print $1}' || true)"
}

purge_packages() {
	[ $# -gt 0 ] || return 0
	DEBIAN_FRONTEND=noninteractive apt-get purge -y -qq "$@" >/dev/null
	say "purged $*"
}

# ---------------------------------------------------------------------------
# Check. Every refusal happens here, before anything stops.
# ---------------------------------------------------------------------------

PENDING=()
for name in "${CLUSTERS[@]}"; do
	if [ -n "$(field "$TO" "$name" 1)" ]; then
		say "$name is on $TO"
		continue
	fi
	from="$(old_versions_of "$name" | sort -n | tail -n 1)"
	[ -n "$from" ] || die "no cluster named $name"
	[ "$(field "$from" "$name" 3)" = "$(port_of "$name")" ] ||
		die "$from/$name is on :$(field "$from" "$name" 3), not :$(port_of "$name")"
	[ "$(field "$from" "$name" 4)" = online ] || die "$from/$name is not online"
	PENDING+=("$from/$name")
done

LEFTOVER=()
for name in "${CLUSTERS[@]}"; do
	[ -n "$(field "$TO" "$name" 1)" ] || continue
	for v in $(old_versions_of "$name"); do
		LEFTOVER+=("$v/$name")
	done
done

if [ "${#PENDING[@]}" -eq 0 ] && [ "${#LEFTOVER[@]}" -eq 0 ]; then
	OUTDATED=()
	while read -r c; do
		[ -z "$c" ] || OUTDATED+=("$c")
	done <<<"$(outdated_extensions)"
	STALE=()
	while read -r c; do
		[ -z "$c" ] || STALE+=("$c")
	done <<<"$(stale_packages)"
	if [ "${#OUTDATED[@]}" -eq 0 ] && [ "${#STALE[@]}" -eq 0 ]; then
		say "every cluster is on $TO; nothing to do"
		exit 0
	fi
	say "every cluster is on $TO; to update: ${OUTDATED[*]:-none}; to purge: ${STALE[*]:-none}"
	if [ "$APPLY" != 1 ]; then
		say "check only; run with --apply to converge"
		exit 0
	fi
	[ "${#OUTDATED[@]}" -eq 0 ] || update_extensions "${OUTDATED[@]}"
	[ "${#STALE[@]}" -eq 0 ] || purge_packages "${STALE[@]}"
	say "done: ${CLUSTERS[*]} on $TO"
	exit 0
fi

listed="$(provision --list-hosts 2>&1)" || die "the playbook does not load: $listed"
matched="$(sed -n 's/^ *hosts (\([0-9]*\)):.*/\1/p' <<<"$listed" | head -n 1)"
[ "${matched:-0}" = 1 ] ||
	die "the playbook matches ${matched:-0} hosts under --limit $LIMIT, not one; pass --limit with this host's inventory name"

PACKAGES=()
for p in "postgresql-$TO" "postgresql-client-$TO" "postgresql-$TO-pgvector"; do
	pkg_installed "$p" || PACKAGES+=("$p")
done

if [ "${#PENDING[@]}" -gt 0 ]; then
	need_bytes=0
	for c in "${PENDING[@]}"; do
		bytes="$(du -sb "$(field "${c%/*}" "${c#*/}" 6)" | awk '{print $1}')"
		need_bytes=$((need_bytes + 2 * bytes))
	done
	free_bytes="$(df --output=avail -B1 /var/lib/postgresql | tail -n 1 | tr -d ' ')"
	[ "$free_bytes" -gt "$need_bytes" ] ||
		die "$free_bytes bytes free under /var/lib/postgresql; the dumps and the upgrade need $need_bytes"
	say "disk: $free_bytes bytes free, $need_bytes needed"
fi

if [ "${#PACKAGES[@]}" -gt 0 ]; then
	say "to install: ${PACKAGES[*]}"
fi

if pkg_installed "postgresql-$TO"; then
	for c in "${PENDING[@]}"; do
		pg_upgradecluster --check -v "$TO" "${c%/*}" "${c#*/}" ||
			die "pg_upgradecluster --check refuses $c"
	done
fi

say "to upgrade: ${PENDING[*]:-none}; to drop: ${LEFTOVER[*]:-none}"
say "restart order: ${RESTART_ORDER[*]}"

if [ "$APPLY" != 1 ]; then
	say "check only; run with --apply to upgrade"
	exit 0
fi

# ---------------------------------------------------------------------------
# Apply.
# ---------------------------------------------------------------------------

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
DUMPS=()
WAS_ACTIVE=()

for unit in "${RESTART_ORDER[@]}"; do
	unit_known "$unit" && systemctl is-active --quiet "$unit" && WAS_ACTIVE+=("$unit")
done

restart_units() {
	local unit
	for unit in "${WAS_ACTIVE[@]}"; do
		systemctl start "$unit" || say "$unit did not start"
	done
}

all_online() {
	local name
	for name in "${CLUSTERS[@]}"; do
		awk -v n="$name" -v p="$(port_of "$name")" '$2 == n && $3 == p && $4 == "online" {f = 1} END {exit !f}' \
			<<<"$(clusters)" || return 1
	done
}

on_failure() {
	trap - ERR
	printf 'pg-upgrade: stopped at line %s\n' "$1" >&2
	clusters >&2
	[ "${#DUMPS[@]}" -eq 0 ] || printf 'pg-upgrade: dumps: %s\n' "${DUMPS[*]}" >&2
	if all_online; then
		restart_units
		say "every cluster is online on its port; restarted ${WAS_ACTIVE[*]:-nothing}"
	else
		say "a cluster is not online on its port; ${WAS_ACTIVE[*]:-nothing} left stopped"
	fi
	exit 1
}
trap 'on_failure $LINENO' ERR
set -E

if [ "${#PACKAGES[@]}" -gt 0 ]; then
	DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
		-o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30 -o Acquire::Retries=3 \
		"${PACKAGES[@]}"
	for c in "${PENDING[@]}"; do
		pg_upgradecluster --check -v "$TO" "${c%/*}" "${c#*/}"
	done
fi

if [ -n "$(field "$TO" main 1)" ]; then
	pg_dropcluster --stop "$TO" main
fi

if [ "${#PENDING[@]}" -gt 0 ]; then
	for unit in "${STOPPED_UNITS[@]}"; do
		if unit_known "$unit"; then
			systemctl stop "$unit"
		fi
	done

	install -d -m 0700 "$BACKUP_DIR"
	for c in "${PENDING[@]}"; do
		from="${c%/*}" name="${c#*/}"
		dump="$BACKUP_DIR/$STAMP-$from-$name.sql.gz"
		install -m 0600 /dev/null "$dump"
		runuser -u postgres -- "/usr/lib/postgresql/$from/bin/pg_dumpall" \
			-h /var/run/postgresql -p "$(port_of "$name")" | gzip >"$dump"
		gzip -t "$dump"
		DUMPS+=("$dump")
		say "dumped $c to $dump ($(stat -c %s "$dump") bytes)"
	done

	for c in "${PENDING[@]}"; do
		from="${c%/*}" name="${c#*/}"
		say "upgrading $c to $TO"
		pg_upgradecluster -v "$TO" -m link "$from" "$name"
		pg_dropcluster --stop "$from" "$name"
		say "$TO/$name is on :$(field "$TO" "$name" 3)"
	done
fi

for c in "${LEFTOVER[@]}"; do
	pg_dropcluster --stop "${c%/*}" "${c#*/}"
	say "dropped $c"
done

provision -e "lagrange_pg_version=$TO" --tags databases,release_env,unit_hardening

for c in $(outdated_extensions); do
	update_extensions "$c"
done

restart_units

# ---------------------------------------------------------------------------
# Health.
# ---------------------------------------------------------------------------

for name in "${CLUSTERS[@]}"; do
	port="$(port_of "$name")"
	[ "$(field "$TO" "$name" 3)" = "$port" ] || die "$TO/$name is not on :$port"
	[ "$(psql_on "$port" postgres "SELECT current_setting('server_version_num')::int / 10000")" = "$TO" ] ||
		die "the server on :$port is not $TO"
done

probe="lagrange_upgrade_probe_$$"
tenants_port="$(port_of tenants)"
psql_on "$tenants_port" postgres "CREATE DATABASE $probe"
template_vector="$(psql_on "$tenants_port" template1 "SELECT 1 FROM pg_extension WHERE extname = 'vector'")"
probe_vector="$(psql_on "$tenants_port" "$probe" "SELECT 1 FROM pg_extension WHERE extname = 'vector'")"
psql_on "$tenants_port" postgres "DROP DATABASE $probe"
[ "$template_vector" = "$probe_vector" ] || die "a database created from template1 does not have vector"

for unit in "${WAS_ACTIVE[@]}"; do
	systemctl is-active --quiet "$unit" || die "$unit is not active"
done

# shellcheck disable=SC2046
purge_packages $(stale_packages)

trap - ERR
say "done: ${CLUSTERS[*]} on $TO${DUMPS[*]:+; dumps: ${DUMPS[*]}}"
