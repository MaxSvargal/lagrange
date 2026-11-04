## 1. The reconciler's status

- [x] 1.1 Record the last pass in `finished/2` and answer `status/0,1`; verify `routing/FR-061/S1`, `routing/FR-061/S2`, `routing/FR-061/S3`; oracle: a reconciler over a source that fails then succeeds, read after each pass.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_reconciler.ex -- `_failed -> state.failing_since || at` became `_failed -> at`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/routing/reconciler_status_test.exs -- "failures keep the time they began"
  Result: `{:ok, _count} -> nil` became `state.failing_since` and failed "a pass that succeeds ends the run of failures"; `:exit, _reason -> :no_router` re-raising failed "no reconciler on the node". A `GenServer.whereis/1` guard survived every edit and was removed: the `:exit` clause already answers an absent name.
- [x] 1.2 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0.
