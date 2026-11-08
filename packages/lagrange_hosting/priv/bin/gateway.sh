# shellcheck shell=bash
# Sourced: GATEWAY_ROOT, GATEWAY_UNIT and gateway_id CHECKOUT, the name of the locked ex_sandbox's gateway release (deployment/FR-091);
# gateway_wire DIR and gateway_compatible CLIENT_DIR GATEWAY_DIR, the wire versions a cutover and the gateway step compare (deployment/FR-222).
# shellcheck disable=SC2034
GATEWAY_ROOT="${LAGRANGE_GATEWAY_ROOT:-/opt/${LAGRANGE_PRODUCT:-${RELEASE_NAME:?gateway: set LAGRANGE_PRODUCT}}/gateway}"
GATEWAY_UNIT="${LAGRANGE_GATEWAY_UNIT:-ex-sandbox-gateway.service}"

gateway_id() {
	local version ref
	version="$(sed -n 's/^ *@version "\([^"]*\)".*/\1/p' "$1/deps/ex_sandbox/mix.exs" 2>/dev/null | head -n 1)"
	ref="$(sed -n 's/^ *"ex_sandbox": {:git, "[^"]*", "\([0-9a-f]\{12\}\).*/\1/p' "$1/mix.lock" 2>/dev/null)"
	[ -n "$version" ] && [ -n "$ref" ] || return 1
	printf '%s-%s\n' "$version" "$ref"
}

# A release built before GATEWAY_WIRE records nothing; every such release spoke 2 and 1.
gateway_wire() {
	if [ -s "$1/GATEWAY_WIRE" ]; then
		head -n 1 "$1/GATEWAY_WIRE"
	else
		echo "2 1"
	fi
}

gateway_compatible() {
	local client gateway version
	client="$(gateway_wire "$1")"
	gateway="$(gateway_wire "$2")"
	for version in $client; do
		case " $gateway " in *" $version "*) return 0 ;; esac
	done
	printf 'speaks gateway wire %s and the gateway speaks %s\n' "$client" "$gateway"
	return 1
}
