#!/usr/bin/env bash
# The after_build deploy step (deployment/FR-274) for the sandbox gateway: record the wire
# version the built release's ex_sandbox client speaks in its GATEWAY_WIRE, then build the
# locked ex_sandbox's gateway release when the gateway root has none, and record the
# versions it speaks (deployment/FR-091, deployment/FR-222).
#
# deploy.sh runs it as the build account in the build checkout, with LAGRANGE_PRODUCT and
# LAGRANGE_RELEASE_DIR, the built release.
set -euo pipefail

: "${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
RELEASE="${LAGRANGE_RELEASE_DIR:?LAGRANGE_RELEASE_DIR names the built release}"
# shellcheck source=packages/lagrange_hosting/priv/bin/gateway.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/gateway.sh"

say() { printf 'gateway-build: %s\n' "$*" >&2; }

smoke_gateway() {
	local rel="$1" erts
	erts="$(echo "$rel"/erts-*)"
	"$rel/bin/ex_sandbox_gateway" eval ':crypto.strong_rand_bytes(1)' >&2 &&
		ROOTDIR="$rel" BINDIR="$erts/bin" EMU=beam PROGNAME=erl \
			"$erts/bin/erlexec" -noshell -eval 'halt().' >&2
}

# GATEWAY_WIRE: the versions REL's ex_sandbox names through Protocol.FUN/0, read from its
# ebin, since a product release's eval would run its runtime config (deployment/FR-222).
# A release without ex_sandbox, or one whose Protocol lacks FUN, records nothing.
record_wire() {
	local rel="$1" fun="$2" ebin versions
	ebin="$(find "$rel/lib" -maxdepth 2 -type d -path '*/ex_sandbox-[0-9]*/ebin' 2>/dev/null | head -n 1)"
	[ -n "$ebin" ] || return 0
	versions="$(elixir -pa "$ebin" -e '
		[fun] = System.argv()
		protocol = ExSandbox.Gateway.Protocol
		fun = String.to_atom(fun)
		if Code.ensure_loaded?(protocol) and function_exported?(protocol, fun, 0),
			do: protocol |> apply(fun, []) |> List.wrap() |> Enum.join(" ") |> IO.puts()
	' "$fun")" || return 1
	[ -z "$versions" ] || printf '%s\n' "$versions" >"$rel/GATEWAY_WIRE"
}

build_gateway() {
	local id work
	id="$(gateway_id .)" || return 0
	[ ! -x "$GATEWAY_ROOT/$id/bin/ex_sandbox_gateway" ] || return 0
	if [ ! -w "$GATEWAY_ROOT" ]; then
		say "$GATEWAY_ROOT is not writable; gateway release $id not built (converge the host with --tags gateway)"
		return 0
	fi
	work="$(mktemp -d)"
	cp -a deps/ex_sandbox/. "$work/"
	rm -rf -- "$GATEWAY_ROOT/.$id.tmp"
	(cd "$work" && MIX_ENV=prod mix deps.get --only prod >&2 && MIX_ENV=prod mix release ex_sandbox_gateway --overwrite --path "$GATEWAY_ROOT/.$id.tmp" >&2)
	rm -rf -- "$work"
	if ! smoke_gateway "$GATEWAY_ROOT/.$id.tmp"; then
		rm -rf -- "$GATEWAY_ROOT/.$id.tmp"
		say "gateway release $id cannot start a sandbox node; not installed"
		return 0
	fi
	if ! record_wire "$GATEWAY_ROOT/.$id.tmp" versions; then
		rm -rf -- "$GATEWAY_ROOT/.$id.tmp"
		say "gateway release $id names no wire versions it can be read for; not installed"
		return 0
	fi
	mv -- "$GATEWAY_ROOT/.$id.tmp" "$GATEWAY_ROOT/$id"
	say "gateway release $id built"
}

record_wire "$RELEASE" client_version || {
	say "the release's gateway wire version cannot be read from its ex_sandbox"
	exit 1
}
build_gateway
