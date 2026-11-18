#!/usr/bin/env bash
# Evaluates the Elixir code on its standard input on the serving slot's node, as
# the serving account, on the slot's own environment (deployment/FR-313), and
# prints what it prints. The node reads the code from this script's standard
# input, so it never appears in an argument list. Exits 2 when no slot serves.
# Runs as root on the host; `mix host.eval` and `host-health.sh` run it.
# LAGRANGE_PRODUCT names the product.
set -euo pipefail

PRODUCT="${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
export LAGRANGE_PRODUCT="$PRODUCT"
HOST_BIN="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DEPLOYED="${LAGRANGE_DEPLOYED:-/opt/$PRODUCT/deployed}"
SLOT_ENV="${LAGRANGE_SLOT_ENV:-/etc/$PRODUCT}"
ENV_FILE="${LAGRANGE_ENV_FILE:-/etc/$PRODUCT/$PRODUCT.env}"
AS="${LAGRANGE_AS_PATH:-/usr/local/bin/lagrange-as}"

current="$(readlink -f "$DEPLOYED/current" || true)"
slot=""
for candidate in a b; do
	if systemctl is-active --quiet "$PRODUCT@$candidate.service" &&
		[ -n "$current" ] && [ "$(readlink -f "$DEPLOYED/slot-$candidate")" = "$current" ]; then
		slot="$candidate"
		break
	fi
done
if [ -z "$slot" ]; then
	printf 'host-eval: no slot of %s serves %s\n' "$PRODUCT" "${current:-no release}" >&2
	exit 2
fi

# shellcheck source=accounts.sh
. "$HOST_BIN/accounts.sh" || exit 2
serve="${LAGRANGE_SERVE_USER:?accounts.env names no LAGRANGE_SERVE_USER}"
set -a
if [ -r "$ENV_FILE" ]; then
	# shellcheck disable=SC1090
	. "$ENV_FILE"
fi
# shellcheck disable=SC1090
. "$SLOT_ENV/slot-$slot.env"
set +a
unset ERL_FLAGS ERL_ZFLAGS

exec "$AS" -n -e "$serve" "$DEPLOYED/slot-$slot/bin/$PRODUCT" rpc \
	'Code.eval_string(IO.read(:stdio, :eof), [], file: "host-eval")'
