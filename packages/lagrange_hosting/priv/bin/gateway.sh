# shellcheck shell=bash
# Sourced: GATEWAY_ROOT, GATEWAY_UNIT, GATEWAY_ELIXIR (LAGRANGE_ELIXIR, else the
# elixir on PATH, else /usr/local/bin/elixir) and gateway_plan, the Elixir that reads
# gateway release names and wire versions (gateway-plan.exs), run as the build account
# through LAGRANGE_AS when that elixir is missing and LAGRANGE_BUILD_USER, from the
# environment or LAGRANGE_ACCOUNTS_ENV, names one (a before_cutover step runs as root);
# gateway_id CHECKOUT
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
gateway_account() { sed -n "s/^$1=//p" "${LAGRANGE_ACCOUNTS_ENV:-/dev/null}" 2>/dev/null | tail -n 1; }
gateway_plan() {
	local as user
	if [ ! -x "$GATEWAY_ELIXIR" ]; then
		user="${LAGRANGE_BUILD_USER:-$(gateway_account LAGRANGE_BUILD_USER)}"
		as="${LAGRANGE_AS:-$(gateway_account LAGRANGE_AS)}"
		as="${as:-/usr/local/bin/lagrange-as}"
		if [ -n "$user" ] && [ -x "$as" ]; then
			"$as" "$user" elixir "$GATEWAY_PLAN" "$@"
			return
		fi
	fi
	gateway_elixir && "$GATEWAY_ELIXIR" "$GATEWAY_PLAN" "$@"
}
gateway_id() { gateway_plan id "$1"; }
gateway_wire() { gateway_plan wire "$1"; }
gateway_compatible() { gateway_plan compatible "$1" "$2"; }

# gateway_adopt SOCKET: the serving release starts its gateway client at SOCKET and moves
# the sandboxes it launched itself to it (deployment/FR-225), through host-eval.sh
# (LAGRANGE_HOST_EVAL, else HOST_BIN's). Prints `moved M of N` and the ids not moved;
# fails when M is below N or the release does not answer.
gateway_adopt() {
	local host_eval out line
	host_eval="${LAGRANGE_HOST_EVAL:-${HOST_BIN:?gateway_adopt: set HOST_BIN or LAGRANGE_HOST_EVAL}/host-eval.sh}"
	case "$1" in
	*'"'* | *'\'* | *'#'*) printf 'gateway_adopt: %s is not a socket path\n' "$1" >&2 && return 2 ;;
	esac
	out="$(printf 'IO.puts(Lagrange.Hosting.Extension.adopt_gateway("%s").summary)\n' "$1" | "$host_eval")" || {
		printf '%s\n' "$out"
		return 1
	}
	line="$(printf '%s\n' "$out" | grep -E '^moved [0-9]+ of [0-9]+' | tail -n 1)"
	printf '%s\n' "${line:-$out}"
	[[ "$line" =~ ^moved\ ([0-9]+)\ of\ ([0-9]+) ]] && [ "${BASH_REMATCH[1]}" = "${BASH_REMATCH[2]}" ]
}
