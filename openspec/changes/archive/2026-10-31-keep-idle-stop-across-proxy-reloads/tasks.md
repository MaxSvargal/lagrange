## 1. The proxy only reloads on a change

- [x] 1.1 `replace_routes/2` returns `{:ok, count}` without posting when `place/3` equals the configuration it read.
  Evidence: on a private `caddy:2-alpine` 2026-10-31, an identical POST left `caddy_http_requests_total` at 3, a changed POST removed the series, and the next request read 1. `caddy_unchanged_write_test.exs` passed through a socat bridge to that container, with both a crawler leg and the fallback route placed.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex -- removed the equal-configuration clause
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/routing/reload_baseline_test.exs -- "an unchanged route set is not written"
- [x] 1.2 `before_write:` runs for a changed configuration before the post; its completer runs after a successful post only.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex -- ran the completer whatever the write answered
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/routing/reload_baseline_test.exs -- "a refused write never runs the completer"

## 2. A marked pass is a known reset

- [x] 2.1 `RequestActivityScrapeWorker.pass_before_reload/0`, and `reload_follows?` from `last_pass/0`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/workers/request_activity_scrape_worker.ex -- the completer set no mark
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/routing/reload_baseline_test.exs -- "the pass before a reload completes with its counts, unmarked until told"
- [x] 2.2 After a marked pass `increases/2` counts from zero and `quiet/2` is authoritative and carries the mark.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/workers/request_activity_scrape_worker.ex -- `quiet/2` read no mark
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/routing/reload_baseline_test.exs -- "a quiet pass after the platform's own route change is authoritative"
- [x] 2.3 `CaddyReconciler.register/2` passes the pass when enabled; one that fails is logged and the write goes on. Verified with `test/lagrange/hosting/routing` and `test/lagrange/hosting/workers`: 96 passed.
