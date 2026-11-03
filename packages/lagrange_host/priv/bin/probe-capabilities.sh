#!/usr/bin/env bash
# Prints the host's sandbox capabilities as the serving account sees them
# (deployment/FR-006, deployment/FR-219/S2): the serving release evaluates
# Lagrange.Hosting.SandboxProbe.run_capabilities/0 inside a user namespace,
# as a release slot runs it. Exits 1 when a gating capability is missing and
# 2 when no release is installed.
#
# Runs as root on the host; `mix host.probe --capabilities` runs it.
# LAGRANGE_PRODUCT names the product.
set -euo pipefail

PRODUCT="${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
export LAGRANGE_PRODUCT="$PRODUCT"
HOST_BIN="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
RELEASE="${LAGRANGE_RELEASE_DIR:-/opt/$PRODUCT/current}"
AS="${LAGRANGE_AS_PATH:-/usr/local/bin/lagrange-as}"
ENV_FILE="${LAGRANGE_ENV_FILE:-/etc/$PRODUCT/$PRODUCT.env}"

if [ ! -x "$RELEASE/bin/$PRODUCT" ]; then
	printf 'probe: no release at %s; deploy first\n' "$RELEASE" >&2
	exit 2
fi
# shellcheck source=accounts.sh
. "$HOST_BIN/accounts.sh" || exit 2
serve="${LAGRANGE_SERVE_USER:?accounts.env names no LAGRANGE_SERVE_USER}"
serve_uid="$(id -u "$serve")"
if [ -r "$ENV_FILE" ]; then
	set -a
	# shellcheck disable=SC1090
	. "$ENV_FILE"
	set +a
fi

exec "$AS" -n -e "$serve" env "XDG_RUNTIME_DIR=/run/user/$serve_uid" \
	unshare --user --map-auto --map-root-user -- \
	"$RELEASE/bin/$PRODUCT" eval 'Lagrange.Hosting.SandboxProbe.run_capabilities()'
