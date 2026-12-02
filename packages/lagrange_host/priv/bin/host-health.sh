#!/usr/bin/env bash
# Asks the serving slot's node what host.deploy reads at the end of its window
# (deployment/FR-223): with no argument, one JSON line holding the sandbox
# records failed by a host cause and those starting past the start's hold
# (null when the release runs no hosting extension) and the firing operator
# alerts' rules, and the published hostnames `host.deploy` requests (deployment/FR-311);
# with `failed`, `starting`, `alerts` or `published`, the records, alerts or hostnames
# behind one, a line each; with `wakes`, `ok|warn wakes: ...`, the wake p50 and
# p95 of the last 7 days (sandbox/FR-333), nothing when the release runs no
# hosting extension. `host-eval.sh` asks; it exits 2 when no slot serves.
#
# Runs as root on the host; `mix host.deploy` and `lagrange-status` run it.
# LAGRANGE_PRODUCT names the product.
set -euo pipefail

PRODUCT="${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
export LAGRANGE_PRODUCT="$PRODUCT"
HOST_BIN="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

case "${1:-counts}" in
counts)
	ask='hosting = List.keymember?(Lagrange.Platform.Application.extensions(), Lagrange.Hosting.Extension, 0)
sandboxes = if hosting, do: Lagrange.Hosting.StrandedSandboxes.count(DateTime.utc_now())
published = if hosting, do: Lagrange.Hosting.PublishedHosts.hostnames()
alerts = Enum.map(Lagrange.Observability.firing_alerts!("", authorize?: false), & &1.rule)
IO.puts(JSON.encode!(%{sandboxes: sandboxes, alerts: alerts, published: published}))'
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
published)
	ask='if List.keymember?(Lagrange.Platform.Application.extensions(), Lagrange.Hosting.Extension, 0),
  do: Enum.each(Lagrange.Hosting.PublishedHosts.hostnames(), &IO.puts/1)'
	;;
wakes)
	ask='if List.keymember?(Lagrange.Platform.Application.extensions(), Lagrange.Hosting.Extension, 0) do
  summary = Lagrange.Hosting.Wakes.summary()
  state = if summary.under_bound? == false, do: "warn ", else: "ok "
  IO.puts(state <> Lagrange.Hosting.Wakes.line(summary))
end'
	;;
*)
	printf 'host-health: %s is not counts, failed, starting, alerts, published or wakes\n' "$1" >&2
	exit 64
	;;
esac

exec "$HOST_BIN/host-eval.sh" <<<"$ask"
