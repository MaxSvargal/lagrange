## 1. Code

- [x] 1.1 Write `web-shell/FR-1949/S1` and `S2` in `packages/lagrange_hosting/test/lagrange/hosting/web/cold_start_test.exs`; translate the unavailable and not-published screens and the snapshot banner, drop `localized_url/2` and the query parameter, add `vary: accept-language`. {tokens: 30000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/web/cold_start.ex -- the page language fixed to "en" in place of the `accept-language` request
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/web/cold_start_test.exs -- "a Russian browser gets the Russian starting screen"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run the gates for `lagrange_hosting` and `lagrange_host`.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
