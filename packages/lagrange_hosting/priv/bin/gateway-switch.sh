#!/usr/bin/env bash
# Switches the host's ex_sandbox gateway to the gateway release the serving release locks
# (deployment/FR-091, deployment/FR-233/S1, deployment/FR-342): under the deploy lock, point
# `current` at it, restart the unit, probe a sandbox launch through it and report how many
# of the running sandboxes came back. The platform starts them again in batches of 3
# (deployment/FR-344), so the wait lasts until the platform's database reads no sandbox
# `starting` and the count is back, or ceil(N/3)*120+60 seconds for N sandboxes
# (LAGRANGE_RELAUNCH_WINDOW overrides it). A failed probe stops and disables the unit, so the
# platform launches sandboxes itself, and the deploy line records `degraded`. With no
# gateway running before, the serving release moves the sandboxes it launched itself to the
# new gateway (deployment/FR-225), and fewer moved than it found records `degraded`. Any other
# failure after `current` moves puts the previous gateway back and restarts it when it ran.
# A gateway that does not speak the serving release's wire version is refused before
# anything moves (deployment/FR-222/S3); LAGRANGE_GATEWAY_CLIENT names another release that
# must speak it too, the one a deploy is about to cut over to (deployment/FR-268).
#
# Runs as root on the host; `mix host.run gateway` runs it, as the command
# lagrange_hosting's roles manifest declares (deployment/FR-275). LAGRANGE_PRODUCT
# names the product. The cutover account runs its installed copy through `sudo -n` with
# --product, --held and --client in place of LAGRANGE_PRODUCT, LAGRANGE_DEPLOY_HELD and
# LAGRANGE_GATEWAY_CLIENT, and only for its own product (deployment/FR-1500/S3). The deploy
# lock and the accounts come from LAGRANGE_HOST_BIN, else the installed bin beside the
# installed steps, else lagrange_host's scripts beside this package in the framework checkout.
set -euo pipefail

say() { printf 'gateway: %s\n' "$*"; }
die() {
	printf 'gateway: %s\n' "$*" >&2
	exit 1
}

caller=""
while [ $# -gt 0 ]; do
	[ $# -ge 2 ] || die "$1 needs a value"
	case "$1" in
	--product) LAGRANGE_PRODUCT="$2" caller="${SUDO_USER:-}" ;;
	--held) export LAGRANGE_DEPLOY_HELD="$2" ;;
	--client) LAGRANGE_GATEWAY_CLIENT="$2" ;;
	*) die "unknown argument $1" ;;
	esac
	shift 2
done

PRODUCT="${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
export LAGRANGE_PRODUCT="$PRODUCT"
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
case "$HERE" in
*/steps/*) HOST_BIN="${LAGRANGE_HOST_BIN:-${HERE%%/steps/*}/bin}" ;;
*) HOST_BIN="${LAGRANGE_HOST_BIN:-$(cd -- "$HERE/../../../lagrange_host/priv/bin" && pwd)}" ;;
esac
SERVING="${LAGRANGE_ROOT:-/opt/$PRODUCT}/deployed/current"
CLIENT="${LAGRANGE_GATEWAY_CLIENT:-$SERVING}"
export LAGRANGE_ACCOUNTS_ENV="${LAGRANGE_ACCOUNTS_ENV:-/etc/$PRODUCT/accounts.env}"
SANDBOX_LAUNCH="${LAGRANGE_SANDBOX_LAUNCH:-/usr/local/bin/$PRODUCT-sandbox-launch}"
RELAUNCH_WINDOW="${LAGRANGE_RELAUNCH_WINDOW:-}"
DB_NAME="${LAGRANGE_DB_NAME:-${PRODUCT}_prod}"
DB_SOCKET="${LAGRANGE_DB_SOCKET:-/var/run/postgresql}"
UNIT="${LAGRANGE_GATEWAY_UNIT:-ex-sandbox-gateway.service}"
CGROUP_ROOT="${LAGRANGE_CGROUP_ROOT:-/sys/fs/cgroup}"
RUN_ROOT="${LAGRANGE_RUN_ROOT:-/run/user}"

[ "$(id -u)" -eq 0 ] || die "runs as root on the host"
# shellcheck source=packages/lagrange_host/priv/bin/deploy-lock.sh
. "$HOST_BIN/deploy-lock.sh"
# shellcheck source=packages/lagrange_host/priv/bin/accounts.sh
. "$HOST_BIN/accounts.sh" || die "$LAGRANGE_ACCOUNTS_ENV is missing"
# shellcheck source=packages/lagrange_hosting/priv/bin/gateway.sh
. "$HERE/gateway.sh"
SERVE_USER="${LAGRANGE_SERVE_USER:?accounts.env names no LAGRANGE_SERVE_USER}"
[ -z "$caller" ] || [ "$caller" = "${LAGRANGE_CUTOVER_USER:-}" ] ||
	die "$caller is not $PRODUCT's cutover account; nothing is switched"
serve_uid="$(id -u "$SERVE_USER")"

running_sandboxes() {
	{ find "$CGROUP_ROOT/user.slice/user-$serve_uid.slice/user@$serve_uid.service/$PRODUCT.slice/$PRODUCT-sandbox.slice" \
		-mindepth 1 -maxdepth 1 -name '*.scope' 2>/dev/null || true; } | wc -l | tr -d ' '
}

starting_sandboxes() {
	runuser -u postgres -- psql -h "$DB_SOCKET" -d "$DB_NAME" -qtAX \
		-c "select count(*) from hosting_records where state = 'starting'" 2>/dev/null | tr -d ' '
}

locked="$(gateway_plan target "$CLIENT")" ||
	die "$(basename -- "$(readlink -f -- "$CLIENT" 2>/dev/null || echo "$CLIENT")") records no gateway release (GATEWAY_ID); deploy first"
[ -x "$GATEWAY_ROOT/$locked/bin/ex_sandbox_gateway" ] ||
	die "$GATEWAY_ROOT has no gateway release $locked; a deploy builds it"
# shellcheck disable=SC2034
DEPLOY_OK_OUTCOME=gateway
deploy_begin "gateway-$locked" || exit 1
for client in "$SERVING" "$CLIENT"; do
	[ -d "$client" ] || continue
	why="$(gateway_compatible "$client" "$GATEWAY_ROOT/$locked")" ||
		die "the release $(basename -- "$(readlink -f -- "$client")") $why ($locked); nothing is switched; roll the product back to a release it speaks, or deploy one"
done
before="$(running_sandboxes)"
adopted=1
systemctl is-active --quiet "$UNIT" || adopted=0
prior="$(readlink "$GATEWAY_ROOT/current" 2>/dev/null || true)"

point() {
	ln -sfn "$1" "$GATEWAY_ROOT/current.new"
	perl -e 'rename($ARGV[0], $ARGV[1]) or die "rename: $!\n"' "$GATEWAY_ROOT/current.new" "$GATEWAY_ROOT/current"
}

restore() {
	local status=$?
	trap - ERR
	if [ -n "$prior" ]; then point "$prior" || true; else rm -f "$GATEWAY_ROOT/current"; fi
	if [ "$adopted" = 1 ] && [ -n "$prior" ]; then
		systemctl enable "$UNIT" || true
		systemctl restart "$UNIT" || true
	fi
	printf 'gateway: the switch to %s failed (exit %s); current names %s again and %s is %s\n' \
		"$locked" "$status" "${prior:-nothing}" "$UNIT" "$(systemctl is-active "$UNIT" 2>/dev/null || true)" >&2
	exit "$status"
}

await_socket() {
	for _ in $(seq 30); do
		[ -S "$socket" ] && break
		sleep 1
	done
}

socket="$RUN_ROOT/$serve_uid/ex-sandbox/gateway.sock"
point "$locked"
[ "$(readlink "$GATEWAY_ROOT/current")" = "$locked" ] ||
	die "$GATEWAY_ROOT/current names $(readlink "$GATEWAY_ROOT/current"), not $locked; nothing is restarted"
trap restore ERR
say "switch to $locked from ${prior:-no gateway} with $before sandboxes running"
systemctl restart "$UNIT"
await_socket
if ! "$SANDBOX_LAUNCH" probe; then
	trap - ERR
	if [ -n "$prior" ]; then point "$prior"; else rm -f "$GATEWAY_ROOT/current"; fi
	old="no previous gateway ran"
	if [ "$adopted" = 1 ] && [ -n "$prior" ]; then
		old="$prior failed its probe too"
		if systemctl enable "$UNIT" && systemctl restart "$UNIT" && await_socket && "$SANDBOX_LAUNCH" probe; then
			die "switch refused: new gateway failed its probe; previous gateway restored ($prior runs; journalctl -u $UNIT names why $locked failed)"
		fi
	fi
	systemctl disable --now "$UNIT"
	rm -f "$socket"
	say "$locked: the probe sandbox did not start through it (journalctl -u $UNIT) and $old; stopped and disabled, so the platform launches sandboxes itself"
	"$SANDBOX_LAUNCH" probe || say "WARNING: the platform's own sandbox launch also fails"
	echo degraded >"$DEPLOY_OUTCOME"
	exit 0
fi
systemctl enable "$UNIT"
trap - ERR
if [ "$adopted" = 0 ]; then
	if moved="$(gateway_adopt "$socket" 2>&1)"; then
		say "$locked: up; $moved"
	else
		say "$locked: up; the platform's sandboxes did not all move to it: $moved"
		echo degraded >"$DEPLOY_OUTCOME"
	fi
	exit 0
fi
window="${RELAUNCH_WINDOW:-$(((before + 2) / 3 * 120 + 60))}"
say "$locked: waiting up to ${window}s for $before sandboxes, 3 at a time"
after=0
for _ in $(seq "$(((window + 4) / 5))"); do
	after="$(running_sandboxes)"
	starting="$(starting_sandboxes)" || starting=""
	[ "$after" -lt "$before" ] || [ "${starting:-0}" != 0 ] || break
	sleep 5
done
say "$locked: relaunched $after of $before sandboxes${starting:+, $starting still starting}"
[ "$after" -ge "$before" ] || echo degraded >"$DEPLOY_OUTCOME"
