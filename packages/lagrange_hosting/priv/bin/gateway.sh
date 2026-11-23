# shellcheck shell=bash
# Sourced: GATEWAY_ROOT, GATEWAY_UNIT, GATEWAY_ELIXIR (LAGRANGE_ELIXIR, else the
# elixir on PATH, else /usr/local/bin/elixir) and gateway_plan, the Elixir that reads
# gateway release names and wire versions (gateway-plan.exs); gateway_id CHECKOUT
# (deployment/FR-091), gateway_wire DIR and gateway_compatible CLIENT_DIR GATEWAY_DIR
# (deployment/FR-222) call it.
# shellcheck disable=SC2034
GATEWAY_ROOT="${LAGRANGE_GATEWAY_ROOT:-/opt/${LAGRANGE_PRODUCT:-${RELEASE_NAME:?gateway: set LAGRANGE_PRODUCT}}/gateway}"
GATEWAY_UNIT="${LAGRANGE_GATEWAY_UNIT:-ex-sandbox-gateway.service}"
GATEWAY_ELIXIR="${LAGRANGE_ELIXIR:-$(command -v elixir || echo /usr/local/bin/elixir)}"
GATEWAY_PLAN="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/gateway-plan.exs"

gateway_elixir() {
	[ -x "$GATEWAY_ELIXIR" ] && return 0
	printf 'gateway: %s is missing; run under the pinned toolchain (<product>-as) or set LAGRANGE_ELIXIR\n' "$GATEWAY_ELIXIR" >&2
	return 2
}
gateway_plan() { gateway_elixir && "$GATEWAY_ELIXIR" "$GATEWAY_PLAN" "$@"; }
gateway_id() { gateway_plan id "$1"; }
gateway_wire() { gateway_plan wire "$1"; }
gateway_compatible() { gateway_plan compatible "$1" "$2"; }
