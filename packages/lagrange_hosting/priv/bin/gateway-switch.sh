#!/usr/bin/env bash
# Switches the host's ex_sandbox gateway to the release the last deploy locked
# (deployment/FR-091, deployment/FR-233/S1): under the deploy lock, point
# `current` at it, restart the unit, probe a sandbox launch through it and
# report how many of the running sandboxes came back. A failed probe stops and
# disables the unit, so the platform launches sandboxes itself, and the deploy
# line records `degraded`. A gateway that does not speak the serving release's
# wire version is refused before anything moves (deployment/FR-222/S3);
# LAGRANGE_GATEWAY_CLIENT names another release to compare, the one a deploy is about to
# cut over to (deployment/FR-268).
#
# Runs as root on the host; `mix host.run gateway` runs it, as the command
# lagrange_hosting's roles manifest declares (deployment/FR-275). LAGRANGE_PRODUCT
# names the product. The deploy lock and the accounts come from lagrange_host's
# scripts beside this package in the framework checkout.
set -euo pipefail

PRODUCT="${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
export LAGRANGE_PRODUCT="$PRODUCT"
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
HOST_BIN="$(cd -- "$HERE/../../../lagrange_host/priv/bin" && pwd)"
BUILD_DIR="${LAGRANGE_BUILD_DIR:-/opt/$PRODUCT/build}"
SERVING="${LAGRANGE_GATEWAY_CLIENT:-${LAGRANGE_ROOT:-/opt/$PRODUCT}/deployed/current}"
export LAGRANGE_ACCOUNTS_ENV="${LAGRANGE_ACCOUNTS_ENV:-/etc/$PRODUCT/accounts.env}"
SANDBOX_LAUNCH="${LAGRANGE_SANDBOX_LAUNCH:-/usr/local/bin/$PRODUCT-sandbox-launch}"
RELAUNCH_WINDOW="${LAGRANGE_RELAUNCH_WINDOW:-300}"
UNIT="${LAGRANGE_GATEWAY_UNIT:-ex-sandbox-gateway.service}"
CGROUP_ROOT="${LAGRANGE_CGROUP_ROOT:-/sys/fs/cgroup}"
RUN_ROOT="${LAGRANGE_RUN_ROOT:-/run/user}"

say() { printf 'gateway: %s\n' "$*"; }
die() {
	printf 'gateway: %s\n' "$*" >&2
	exit 1
}

[ "$(id -u)" -eq 0 ] || die "runs as root on the host"
# shellcheck source=packages/lagrange_host/priv/bin/deploy-lock.sh
. "$HOST_BIN/deploy-lock.sh"
# shellcheck source=packages/lagrange_host/priv/bin/accounts.sh
. "$HOST_BIN/accounts.sh" || die "$LAGRANGE_ACCOUNTS_ENV is missing"
# shellcheck source=packages/lagrange_hosting/priv/bin/gateway.sh
. "$HERE/gateway.sh"
SERVE_USER="${LAGRANGE_SERVE_USER:?accounts.env names no LAGRANGE_SERVE_USER}"
serve_uid="$(id -u "$SERVE_USER")"

running_sandboxes() {
	{ find "$CGROUP_ROOT/user.slice/user-$serve_uid.slice/user@$serve_uid.service/$PRODUCT.slice/$PRODUCT-sandbox.slice" \
		-mindepth 1 -maxdepth 1 -name '*.scope' 2>/dev/null || true; } | wc -l | tr -d ' '
}

locked="$(gateway_id "$BUILD_DIR")" || die "$BUILD_DIR locks no ex_sandbox; deploy first"
[ -x "$GATEWAY_ROOT/$locked/bin/ex_sandbox_gateway" ] ||
	die "$GATEWAY_ROOT has no gateway release $locked; a deploy builds it"
# shellcheck disable=SC2034
DEPLOY_OK_OUTCOME=gateway
deploy_begin "gateway-$locked" || exit 1
if [ -d "$SERVING" ]; then
	why="$(gateway_compatible "$SERVING" "$GATEWAY_ROOT/$locked")" ||
		die "the serving release $(basename -- "$(readlink -f -- "$SERVING")") $why ($locked); nothing is switched; roll the product back to a release it speaks, or deploy one"
fi
before="$(running_sandboxes)"
adopted=1
systemctl is-active --quiet "$UNIT" || adopted=0
ln -sfn "$locked" "$GATEWAY_ROOT/current.new"
perl -e 'rename($ARGV[0], $ARGV[1]) or die "rename: $!\n"' "$GATEWAY_ROOT/current.new" "$GATEWAY_ROOT/current"
[ "$(readlink "$GATEWAY_ROOT/current")" = "$locked" ] ||
	die "$GATEWAY_ROOT/current names $(readlink "$GATEWAY_ROOT/current"), not $locked; nothing is restarted"
say "switch to $locked with $before sandboxes running"
systemctl restart "$UNIT"
socket="$RUN_ROOT/$serve_uid/ex-sandbox/gateway.sock"
for _ in $(seq 30); do
	[ -S "$socket" ] && break
	sleep 1
done
if ! "$SANDBOX_LAUNCH" probe; then
	systemctl disable --now "$UNIT"
	rm -f "$socket"
	say "$locked: the probe sandbox did not start through it (journalctl -u $UNIT); stopped and disabled, so the platform launches sandboxes itself"
	"$SANDBOX_LAUNCH" probe || say "WARNING: the platform's own sandbox launch also fails"
	echo degraded >"$DEPLOY_OUTCOME"
	exit 0
fi
systemctl enable "$UNIT"
if [ "$adopted" = 0 ]; then
	say "$locked: up; the platform's $before sandboxes move to it at the next deploy"
	exit 0
fi
after=0
for _ in $(seq "$RELAUNCH_WINDOW"); do
	after="$(running_sandboxes)"
	[ "$after" -lt "$before" ] || break
	sleep 1
done
say "$locked: relaunched $after of $before sandboxes"
[ "$after" -ge "$before" ] || echo degraded >"$DEPLOY_OUTCOME"
