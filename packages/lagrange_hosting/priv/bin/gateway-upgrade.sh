#!/usr/bin/env bash
# The before_cutover deploy step (deployment/FR-273) that upgrades the sandbox gateway a
# release needs (deployment/FR-268): when the release about to serve shares no wire version
# with the running gateway, switch the gateway to the locked release and require its unit
# active afterwards. A compatible release, or no running gateway, restarts nothing.
#
# deploy.sh runs it as root under the lock it holds, with LAGRANGE_PRODUCT,
# LAGRANGE_RELEASE_DIR, LAGRANGE_DEPLOY_HELD and LAGRANGE_HOST_BIN, the lagrange_host
# scripts of the build.
set -euo pipefail

: "${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
RELEASE="${LAGRANGE_RELEASE_DIR:?LAGRANGE_RELEASE_DIR names the release about to serve}"
HOST_BIN="${LAGRANGE_HOST_BIN:?LAGRANGE_HOST_BIN names the lagrange_host scripts}"
# shellcheck source=packages/lagrange_host/priv/bin/gateway.sh
. "$HOST_BIN/gateway.sh"

say() { printf 'gateway-upgrade: %s\n' "$*"; }

if ! systemctl is-active --quiet "$GATEWAY_UNIT"; then
	say "$GATEWAY_UNIT is not running; nothing to upgrade"
	exit 0
fi
if why="$(gateway_compatible "$RELEASE" "$GATEWAY_ROOT/current")"; then
	say "$(basename -- "$RELEASE") speaks the running gateway's wire; nothing is restarted"
	exit 0
fi
say "$(basename -- "$RELEASE") $why; switching the gateway before the cutover"
LAGRANGE_GATEWAY_CLIENT="$RELEASE" "$HOST_BIN/gateway-switch.sh"
systemctl is-active --quiet "$GATEWAY_UNIT" || {
	say "$GATEWAY_UNIT is not active after the switch, so $(basename -- "$RELEASE") could not launch sandboxes; the cutover stops and the serving release is untouched" >&2
	exit 1
}
