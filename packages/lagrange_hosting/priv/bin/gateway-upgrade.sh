#!/usr/bin/env bash
# The before_cutover deploy step (deployment/FR-273) that upgrades the sandbox gateway a
# release needs (deployment/FR-268): when the release about to serve shares no wire version
# with the running gateway, switch the gateway to the locked release and require its unit
# active afterwards. A compatible release, or no running gateway, restarts nothing.
#
# deploy.sh runs it as root under the lock it holds, with LAGRANGE_PRODUCT,
# LAGRANGE_RELEASE_DIR and LAGRANGE_DEPLOY_HELD; a rollback runs it for the release it
# switches back to, so a release the running gateway cannot speak is never switched to
# with the gateway left behind.
set -euo pipefail

: "${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
RELEASE="${LAGRANGE_RELEASE_DIR:?LAGRANGE_RELEASE_DIR names the release about to serve}"
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=packages/lagrange_hosting/priv/bin/gateway.sh
. "$HERE/gateway.sh"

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
LAGRANGE_GATEWAY_CLIENT="$RELEASE" "$HERE/gateway-switch.sh"
systemctl is-active --quiet "$GATEWAY_UNIT" || {
	say "$GATEWAY_UNIT is not active after the switch, so $(basename -- "$RELEASE") could not launch sandboxes; the cutover stops and the serving release is untouched" >&2
	exit 1
}
