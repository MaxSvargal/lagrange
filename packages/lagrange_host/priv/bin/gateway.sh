# shellcheck shell=bash
# shellcheck source=packages/lagrange_host/priv/bin/old-names.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/old-names.sh"
# Sourced: GATEWAY_ROOT and gateway_id CHECKOUT, the name of the locked ex_sandbox's gateway release (deployment/FR-091).
# shellcheck disable=SC2034
GATEWAY_ROOT="${LAGRANGE_GATEWAY_ROOT:-/opt/${LAGRANGE_PRODUCT:-${RELEASE_NAME:?gateway: set LAGRANGE_PRODUCT}}/gateway}"

gateway_id() {
	local version ref
	version="$(sed -n 's/^ *@version "\([^"]*\)".*/\1/p' "$1/deps/ex_sandbox/mix.exs" 2>/dev/null | head -n 1)"
	ref="$(sed -n 's/^ *"ex_sandbox": {:git, "[^"]*", "\([0-9a-f]\{12\}\).*/\1/p' "$1/mix.lock" 2>/dev/null)"
	[ -n "$version" ] && [ -n "$ref" ] || return 1
	printf '%s-%s\n' "$version" "$ref"
}
