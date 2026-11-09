#!/usr/bin/env bash
# Asks the serving slot's node what host.deploy reads at the end of its window
# (deployment/FR-223): with no argument, one JSON line holding the sandbox
# records failed by a host cause and those starting past the start's hold
# (null when the release runs no hosting extension) and the firing operator
# alerts' rules; with `failed`, `starting` or `alerts`, the records or alerts
# behind one count, a line each. Exits 2 when no slot serves.
#
# Runs as root on the host; `mix host.deploy` runs it. LAGRANGE_PRODUCT names
# the product.
set -euo pipefail

PRODUCT="${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
export LAGRANGE_PRODUCT="$PRODUCT"
HOST_BIN="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DEPLOYED="${LAGRANGE_DEPLOYED:-/opt/$PRODUCT/deployed}"
SLOT_ENV="${LAGRANGE_SLOT_ENV:-/etc/$PRODUCT}"
ENV_FILE="${LAGRANGE_ENV_FILE:-/etc/$PRODUCT/$PRODUCT.env}"
AS="${LAGRANGE_AS_PATH:-/usr/local/bin/lagrange-as}"

case "${1:-counts}" in
counts)
	ask='hosting = List.keymember?(Lagrange.Platform.Application.extensions(), Lagrange.Hosting.Extension, 0)
sandboxes = if hosting, do: Lagrange.Hosting.StrandedSandboxes.count(DateTime.utc_now())
alerts = Enum.map(Lagrange.Observability.firing_alerts!("", authorize?: false), & &1.rule)
IO.puts(JSON.encode!(%{sandboxes: sandboxes, alerts: alerts}))'
	;;
failed)
	ask='require Ash.Query
causes = Lagrange.Hosting.Workers.ColdStartWorker.host_causes()
Lagrange.Hosting.SandboxRecord
|> Ash.Query.filter(state == :failed and failure_reason in ^causes)
|> Ash.read!(authorize?: false)
|> Enum.each(&IO.puts("#{&1.id} #{&1.failure_reason} #{&1.state_changed_at}"))'
	;;
starting)
	ask='require Ash.Query
cutoff = DateTime.add(DateTime.utc_now(), -Lagrange.Hosting.ApplicationLiveness.hold_ms(), :millisecond)
Lagrange.Hosting.SandboxRecord
|> Ash.Query.filter(state == :starting and state_changed_at < ^cutoff)
|> Ash.read!(authorize?: false)
|> Enum.each(&IO.puts("#{&1.id} starting since #{&1.state_changed_at}"))'
	;;
alerts)
	ask='Lagrange.Observability.firing_alerts!("", authorize?: false)
|> Enum.each(&IO.puts("#{&1.rule} fired #{&1.fired_at}"))'
	;;
*)
	printf 'host-health: %s is not counts, failed, starting or alerts\n' "$1" >&2
	exit 64
	;;
esac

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
	printf 'host-health: no slot of %s serves %s\n' "$PRODUCT" "${current:-no release}" >&2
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

exec "$AS" -n -e "$serve" "$DEPLOYED/slot-$slot/bin/$PRODUCT" rpc "$ask"
