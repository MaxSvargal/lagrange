#!/usr/bin/env bash
# The before_cutover deploy step (deployment/FR-273): while the gateway unit runs, switch it to
# the gateway release the release about to serve locks whenever it runs another one
# (deployment/FR-342), and require the unit active afterwards. A release no gateway it can
# switch to speaks stops the cutover (deployment/FR-222). gateway-plan.exs decides.
#
# deploy.sh runs it as root under the lock it holds, with LAGRANGE_PRODUCT,
# LAGRANGE_RELEASE_DIR and LAGRANGE_DEPLOY_HELD; a rollback runs it for the release it
# switches back to.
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
plan="$(gateway_plan plan "$RELEASE" "$GATEWAY_ROOT")" || {
	say "${plan#refuse }" >&2
	exit 1
}
case "$plan" in
keep\ *)
	say "${plan#keep }"
	exit 0
	;;
esac
read -r _ locked message <<<"$plan"
say "$message; switching the gateway before the cutover"
LAGRANGE_GATEWAY_CLIENT="$RELEASE" "$HERE/gateway-switch.sh" || {
	say "the switch to $locked failed, so the cutover stops and the serving release is untouched; the gateway runs $(basename -- "$(readlink "$GATEWAY_ROOT/current" || echo none)")" >&2
	exit 1
}
systemctl is-active --quiet "$GATEWAY_UNIT" || {
	say "$GATEWAY_UNIT is not active after the switch, so $(basename -- "$RELEASE") could not launch sandboxes; the cutover stops and the serving release is untouched" >&2
	exit 1
}
say "the gateway runs $(basename -- "$(readlink "$GATEWAY_ROOT/current")"), the release locks $locked"
