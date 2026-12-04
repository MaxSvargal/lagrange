## 1. Owner decisions

- [x] 1.1 Owner decision, the paid promise. Answered 2026-11-19 (original in chat and in `~/.claude/orchestrator/decisions.tsv`, given in Russian, recorded here in English): add an operator switch for sleeping or evicting paid production, as an escape hatch under load. Active users displace old, inactive ones. Previews are evicted automatically; production is evicted when no other memory can be found for active users, the oldest and least visited first. Updated the same day: production eviction is on by default; it is switched at runtime from the admin settings with no restart; production is evicted from the lowest plan up (free, then pro, and so on), the least recently visited first within a plan; an active free user's start outranks an old inactive production app; never refuse service, evict at once when a candidate exists, and when none exists wait, bounded, showing progress. Not the draft's recommendation (D3); the specs delta is amended accordingly (`sandbox/FR-329`, `sandbox/FR-334`, `sandbox/FR-335`, `tenancy/FR-012`), and the opt-in is a Non-Goal.
- [ ] 1.2 Owner decision, the price: whether an always-running app that may be evicted costs less, or counts differently against a plan's limit. Verify: the answer is recorded under this task and becomes a `billing` change of its own when it changes a price.
  Decision: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: an evictable always-running app costs the same and counts the same against a plan's limit as any other always-running app; no price changes, so no `billing` change follows. Reason: a person is never charged differently for a host-side choice they cannot see, and a price cut can come later as its own change.

## 1a. Production eviction under pressure

- [x] 1a.1 Rank always-running candidates in `Lagrange.Hosting.Beam.Eviction` after the previews of `sandbox/FR-325`: idle for `:evict_production_idle_ms` (24 hours since 1a.5), the lowest plan first by `Lagrange.Tenancy.Plans.keys/0`, never visited and then least recently visited first within a plan; only on gateways where `Eviction.production?/1` is true; oracle: `sandbox/FR-329/S1` to S3 and `tenancy/FR-012/S3` in `packages/lagrange_hosting/test/lagrange/hosting/beam/pressure_eviction_test.exs`, S1 failing when the plan order is ignored.
- [x] 1a.2 Add `evict_production` (nullable boolean) and the operator-only `set_production_eviction` update to `Lagrange.Hosting.Beam.Gateway`, the `Lagrange.Hosting.set_production_eviction/3` interface, and the `evict_production_under_pressure` config key (env `LAGRANGE_EVICT_PRODUCTION_UNDER_PRESSURE`, default true) to the hosting extension; oracle: `sandbox/FR-335/S1` in the same file.
- [x] 1a.3 Make `BootRecovery` leave stopped an always-running sandbox whose latest stop is an eviction (`Eviction.evicted/1`), and skip the stop notification for `reason: :evicted` in `Lifecycle`; the cold-start path already wakes it as an owed start; oracle: `sandbox/FR-334/S1` and S2 in the same file.
- [x] 1a.5 Owner decision 2026-11-20 (in chat, recorded in English): evict production only when nobody visited it for a long time, and start evicted production again whenever memory frees. Raise `:evict_production_idle_ms` to 24 hours, and add `Eviction.rewarm/0` run by `SampleGateways` every round; oracle: `sandbox/FR-329/S1` (a Pro app visited 10 hours ago is kept) and `sandbox/FR-336/S1`, S2 in `packages/lagrange_hosting/test/lagrange/hosting/beam/pressure_eviction_test.exs`.
- [ ] 1a.4 Axonn: generate the migration for `hosting_beam_gateways.evict_production` and `hosting_deployments.waiting_since`/`wait_detail` with `mix ash.codegen`, and give `GatewayLive` the switch; oracle: an Axonn LiveView test that the switch reaches `set_production_eviction`. On Axonn branch `claude/evict-admin-toggle`.

## 2. Measure the wake

- [x] 2.1 Emit `[:lagrange, :hosting, :wake, :ready]` from the application liveness success after a cold start, with `duration_ms` from the cold-start job's `inserted_at`, `environment_id`, `cause` and `waited`, declare it in `Lagrange.Hosting.Telemetry`, and store the duration in the operation log; oracle: `sandbox/FR-333/S1` in `packages/lagrange_hosting/test/lagrange/hosting/wake_telemetry_test.exs` fails when the event is emitted at sandbox reachability instead of the application answering.
  - Verify: landed as task 3.1 of `wake-sleeping-sites-on-their-requests` (80eaf82d47): `Lagrange.Hosting.Wakes.ready/3` from `StartApplication`, declared in `Lagrange.Hosting.Telemetry`, a `:start` operation record with detail `wake:<cause>`; `sandbox/FR-333/S1` (2 tests) green there. Not rerun in this lane.
  - Fault-injection: the wake event emitted before the application answers (recorded in that change) / Caught-by: `sandbox/FR-333/S1` in `wake_telemetry_test.exs` (0 of 2 passed)
- [x] 2.2 Report wake p50 and p95 over 7 days in the host status (`packages/lagrange_host`), with the median code of `Publish.Estimate.medians/1` as the model; oracle: `sandbox/FR-333/S2` in `packages/lagrange_host/test/host_wake_percentiles_test.exs` over the four recorded wakes of the scenario.
  - Verify: `host-health.sh wakes` prints `ok|warn ` and `Wakes.line(Wakes.summary())` from the serving release (nothing without the hosting extension); `lagrange-status`, and so `mix host.status`, adds the `wakes` item, `warn` over the 25 s bound and when the release cannot be asked. The percentiles stay `Wakes.of/1` (landed with 80eaf82d47, its 2/4/6/30 case in `host_wake_bound_test.exs`). Also closes `wake-sleeping-sites-on-their-requests` task 3.3. Tests written, not run in this lane (no-check mode).
  - Fault-injection: `wakes()` left out of the reader's full item list / Caught-by: `sandbox/FR-333/S2` in `host_wake_percentiles_test.exs` (expected 3 of 4 red; not run)
- [ ] 2.3 Measure p50/p95 wake time on the Axonn production host over at least 20 wakes of `:on_demand` environments, and record the numbers and the slowest step under this task and in design.md's Context; oracle: the recorded host status lines.

## 4. Snapshot

- [x] 4.1 Add `Lagrange.Hosting.Routing.PageSnapshot` after `CrawlerFile`'s shape (denormalised `tenant_id`, environment reference with `on_delete: :delete`, the same policies) and its migration; oracle: `mix gatehouse.openspec.ash_verify let-idle-production-apps-sleep` grades the contract's resource claims.
  - Verify: `page_snapshot_capture_test.exs` 4/4 green over the resource and its test migration; `ash_verify` cannot grade this change from the root (it resolves the test paths at the root, and `Lagrange.Hosting.Beam.Gateway` is missing from its DSL view), named in the hand-back.
  - Fault-injection: none (a resource with no behaviour of its own) / Caught-by: n/a
- [x] 4.2 Capture the snapshot in `IdleSandboxSweepWorker` before the stop: `/` and same-site links one level deep, no cookies sent, 200 only, no `Set-Cookie`, not `no-store` or `private`, `snapshot_max_bytes` and a 10 s budget, replacing the set in one transaction; oracle: `sandbox/FR-330/S1` to S3 in `packages/lagrange_hosting/test/lagrange/hosting/workers/page_snapshot_capture_test.exs` against a local Plug app, S3 failing when a capture error skips the stop.
  - Verify: `sandbox/FR-330/S1` to S3 green against a raw TCP stub that answers 400 to a cookie.
  - Fault-injection: the `Set-Cookie` check dropped; a sweep match on the capture result / Caught-by: S2 red; S3 red
- [x] 4.3 Delete an environment's snapshot when a deployment goes live; oracle: `sandbox/FR-330/S4` in the same file.
  - Verify: `sandbox/FR-330/S4` green.
  - Fault-injection: the `DiscardPageSnapshot` change absent (the test was red before it) / Caught-by: S4 red

## 5. Serving while waking

- [x] 5.1 In `Lagrange.Hosting.Web.ColdStart`, answer a cookie-less `GET`/`HEAD` for a captured path from the snapshot with `200`, `Cache-Control: no-store`, `X-Lagrange-Snapshot`, the banner and the swap script, after the crawler file and with the start still requested; every other request keeps today's answer; oracle: `sandbox/FR-331/S1` and S2 in `packages/lagrange_hosting/test/lagrange/hosting/web/cold_start_snapshot_test.exs`, S2 failing when a request with a cookie gets the snapshot.
  - Verify: `sandbox/FR-331/S1` and S2 green in `cold_start_snapshot_test.exs` (3 tests), the rest of `test/lagrange/hosting/web` unchanged and green.
  - Fault-injection: the `cookie` header left out of the anonymous check / Caught-by: S2 red
- [x] 5.2 Make the swap script replace the page once a `HEAD` probe gets a non-503 answer, and hold a submitted form until then; oracle: `sandbox/FR-331/S3` and S4 in `packages/lagrange_hosting/test/lagrange/hosting/web/cold_start_snapshot_browser_test.exs` with `lagrange_browser`, S4 failing when the form posts to the sleeping host.
  - Verify: `sandbox/FR-331/S3` and S4 green with `--include integration_docker` (2 tests, about 9 s) in the browser image, over the page the plug served, with `page.route` standing in for the site.
  - Fault-injection: the swap script's submit listener lets the form through while asleep / Caught-by: S4 red
- [x] 5.3 Hold a waking request up to `hold_ms` (8000 default, 0 off) with at most 32 held per environment, then answer `307` to the same URL or fall back to the snapshot or the page; oracle: `sandbox/FR-332/S1` to S3 in `packages/lagrange_hosting/test/lagrange/hosting/web/cold_start_hold_test.exs` with a fake start of 3 s and one longer than the hold.
  - Verify: `sandbox/FR-332/S1` to S3 green in `cold_start_hold_test.exs` (3 tests, about 7 s); the package suite sets `hold_ms: 0` so the other cold-start tests answer at once. A request the snapshot can answer gets it at once, not after the hold: the visitor sees the page sooner, and the swap script brings the live page.
  - Fault-injection: the per-environment bound check removed / Caught-by: S3 red
- [x] 5.4 Add `hold_ms` and `snapshot_max_bytes` to the hosting extension's config keys and the hosting usage rules, and a `CHANGELOG.md` entry and `api.snapshot` rows; oracle: `mix gatehouse.api` and `mix gatehouse.surface` pass.
  - Verify: `mix gatehouse.api` (31 snapshots match) and `mix gatehouse.surface` exit 0; `PageSnapshot` and `SnapshotCapture` are `tier: :internal`, the size read sits in `ColdStart` config. Hosting web and workers suites: 35 passed.
  - Fault-injection: none, config keys and docs only

## 6. Products

- [ ] 6.2 Axonn: amend its `sandbox/FR-273` (a paid production environment is always running, and may be stopped while idle to make room) and `sandbox/FR-277/S3` (a stored anonymous snapshot may be served while waking, with 5.1) through an Axonn change; oracle: Axonn's `mix openspec.check` passes with the amended text.

## 7. Gates

- [ ] 7.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0.
