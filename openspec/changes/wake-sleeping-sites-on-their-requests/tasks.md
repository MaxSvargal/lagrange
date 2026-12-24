## 1. Re-warm only what was visited (`sandbox/FR-347`)

- [x] 1.1 Write `sandbox/FR-347/S1` and `S2` in `packages/lagrange_hosting/test/lagrange/hosting/beam/pressure_eviction_test.exs`, then give `Eviction.rewarm/0` the window `:rewarm_visited_within_ms` (24 h, `LAGRANGE_REWARM_VISITED_WITHIN_HOURS`) and skip a sandbox whose last request is older or unknown. {tokens: 40000}
  Verify: the two scenarios pass; S2 fails on the base.
  Fault-injection: `rewarm/0` keeps every evicted sandbox (the window check forced true).
  Caught-by: `sandbox/FR-347/S2` in `pressure_eviction_test.exs` (1 of 2 FR-347/S2 tests failed).

## 2. Forward the held request (`sandbox/FR-348`)

- [x] 2.1 Write `sandbox/FR-348/S1` and `S2` against `Lagrange.Hosting.Web.ColdStart` with a stub application, then forward a held request once the sandbox runs: read the body in the plug for a held request only (bounded by the endpoint's body limit), send it to the sandbox's upstream with its method and headers, and answer with the application's response; hold a request without `Accept: text/html` up to 25 s (`:webhook_hold_ms`). {tokens: 80000}
  Verify: the two scenarios pass; S1 fails on the base (a `307`).
  Fault-injection: the forward turned off (every held request takes the page hold and its redirect).
  Caught-by: `sandbox/FR-348/S1` in `cold_start_forward_test.exs` (503 in place of 201).
  Decision (orchestrator 2026-11-28): a browser request (`Accept: text/html`) keeps the `307` to the same URL after the page hold, which repeats its method and body, so the browser loses nothing. FR-348's "every held request" is read as every non-HTML request; its spec text is left to a follow-up draft.

## 3. Measure and shorten the wake (`sandbox/FR-349`)

- [x] 3.1 Finish tasks 2.1 and 2.2 of `let-idle-production-apps-sleep` (wake telemetry, p50/p95 in the host status), and add the 25 s bound to the host status line; oracle `sandbox/FR-349/S1`. {tokens: 40000}
  Verify: `sandbox/FR-349/S1` (3 tests) in `host_wake_bound_test.exs` and `sandbox/FR-333/S1` (2 tests) in `wake_telemetry_test.exs` pass; `Wakes.line/1` is the status line, not yet read by the host's `lagrange-status`.
  Fault-injection: the wake event emitted before the application answers; the 7-day window dropped from `Wakes.summary/1`.
  Caught-by: `sandbox/FR-333/S1` in `wake_telemetry_test.exs` (0 of 2 passed); `sandbox/FR-349/S1` in `host_wake_bound_test.exs` (count 5 for 4).
- [ ] 3.2 Measure 20 wakes on the Axonn production host, record p50, p95 and the slowest step under this task, then shorten that step. {tokens: 60000}
- [ ] 3.3 Show `Wakes.line/1` in `lagrange-status` through a `wakes` case in `host-health.sh`; oracle `sandbox/FR-333/S2`. {tokens: 20000} {tier: standard}

## 4. Gates

- [ ] 4.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
