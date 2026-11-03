## Context

`CaddyReconciler` runs each pass as a task and answers `reconcile/1` and `confirm/2` callers with the result. The result is dropped once the callers are answered. See proposal.md, Why.

## Goals / Non-Goals

**Goals:** a caller can read the last outcome cheaply and often, while a pass is running.

**Non-Goals:** history beyond the current run of failures, and any change to pass scheduling.

## Decisions

- **State in the GenServer, read by `GenServer.call(:status)`.** The pass already finishes in `finished/2`; recording `%{result, at, failing_since}` there is one assignment. A pass runs outside the loop, so `:status` never waits on the proxy. Alternative: an ETS table written by the task. Rejected: a second owner of the same fact, for a read that is not hot.
- **`failing_since` kept across failures, cleared by success.** "Since when" is what tells a passing blip from a dead edge, and it is the thing the log could not say.
- **`:no_router` on a missing process, as `confirm/2` answers.** Callers in a product run on nodes with and without a reconciler (development with the edge off, tests).
- **Enforcement:** `routing/FR-061/S1`–`S3` in `packages/lagrange_hosting/test/lagrange/hosting/routing/reconciler_status_test.exs`, with a fault-injection record per behaviour under tasks.md.

## Reuse record

- `CaddyReconciler.confirm/2`: waits for a fresh pass; a status read must not start one. Kept as it is, and its `:no_router` handling is the model.
- `[:lagrange, :routing, :caddy, :reconciled]` telemetry: carries counts, not the error or a time. A product could aggregate it, but every product would rebuild the same state.
- `Lagrange.Observability.AlertRule`: rules over declared objectives and metrics, not a process's state. Not a fit for an on-demand read.
- `LagrangeWeb.Plugs.Health`: the load balancer's check. Excluded by the proposal's Non-Goals.

## Risks / Trade-offs

- [The status names only this node's reconciler] → a product reads it where it runs its edge, which is where the reconciler runs.
