## 1. Owner decisions

- [ ] 1.1 Owner decision, the paid promise: keep paid production always running by default with an opt-in "sleep when idle" (recommended, design.md D3), or sleep every production app after an hour by default (design.md D1), or sleep paid apps only under memory pressure (design.md D2), or not now. Verify: the answer is recorded under this task with its date, and the specs delta is amended through an SCR if it is not the recommendation.
- [ ] 1.2 Owner decision, the price: what an environment that sleeps when idle costs or how it counts against a plan's limit (for example: sleeping apps count half, or do not count, against the plan's app limit). Verify: the answer is recorded under this task and becomes a `billing` change of its own when it changes a price.

## 2. Measure the wake

- [ ] 2.1 Emit `[:lagrange, :hosting, :wake, :ready]` from the application liveness success after a cold start, with `duration_ms` from the cold-start job's `inserted_at`, `environment_id`, `cause` and `waited`, declare it in `Lagrange.Hosting.Telemetry`, and store the duration in the operation log; oracle: `sandbox/FR-333/S1` in `packages/lagrange_hosting/test/lagrange/hosting/wake_telemetry_test.exs` fails when the event is emitted at sandbox reachability instead of the application answering.
- [ ] 2.2 Report wake p50 and p95 over 7 days in the host status (`packages/lagrange_host`), with the median code of `Publish.Estimate.medians/1` as the model; oracle: `sandbox/FR-333/S2` in `packages/lagrange_host/test/host_wake_percentiles_test.exs` over the four recorded wakes of the scenario.
- [ ] 2.3 Measure p50/p95 wake time on the Axonn production host over at least 20 wakes of `:on_demand` environments, and record the numbers and the slowest step under this task and in design.md's Context; oracle: the recorded host status lines.

## 3. Opt-in sleep

- [ ] 3.1 Add `sleep_when_idle` and the `choose_sleep_when_idle` update action to `Lagrange.Hosting.Environment`, with the template's owner check, and generate the migration with `mix ash.codegen add_sleep_when_idle`; oracle: `sandbox/FR-329/S4` (a member of another account is refused).
- [ ] 3.2 Make `DeriveAvailability` give a paid production environment with `sleep_when_idle` `:on_demand` and 3600 s, and make withdrawing it go back through `start_when_kept_up/1`; oracle: `sandbox/FR-329/S1` to S3 and `tenancy/FR-012/S3` in `packages/lagrange_hosting/test/lagrange/hosting/sleep_when_idle_test.exs`, failing when the flag is ignored or the timeout stays 900 s.

## 4. Snapshot

- [ ] 4.1 Add `Lagrange.Hosting.Routing.PageSnapshot` after `CrawlerFile`'s shape (denormalised `tenant_id`, environment reference with `on_delete: :delete`, the same policies) and its migration; oracle: `mix gatehouse.openspec.ash_verify let-idle-production-apps-sleep` grades the contract's resource claims.
- [ ] 4.2 Capture the snapshot in `IdleSandboxSweepWorker` before the stop: `/` and same-site links one level deep, no cookies sent, 200 only, no `Set-Cookie`, not `no-store` or `private`, `snapshot_max_bytes` and a 10 s budget, replacing the set in one transaction; oracle: `sandbox/FR-330/S1` to S3 in `packages/lagrange_hosting/test/lagrange/hosting/workers/page_snapshot_capture_test.exs` against a local Plug app, S3 failing when a capture error skips the stop.
- [ ] 4.3 Delete an environment's snapshot when a deployment goes live; oracle: `sandbox/FR-330/S4` in the same file.

## 5. Serving while waking

- [ ] 5.1 In `Lagrange.Hosting.Web.ColdStart`, answer a cookie-less `GET`/`HEAD` for a captured path from the snapshot with `200`, `Cache-Control: no-store`, `X-Lagrange-Snapshot`, the banner and the swap script, after the crawler file and with the start still requested; every other request keeps today's answer; oracle: `sandbox/FR-331/S1` and S2 in `packages/lagrange_hosting/test/lagrange/hosting/web/cold_start_snapshot_test.exs`, S2 failing when a request with a cookie gets the snapshot.
- [ ] 5.2 Make the swap script replace the page once a `HEAD` probe gets a non-503 answer, and hold a submitted form until then; oracle: `sandbox/FR-331/S3` and S4 in `packages/lagrange_hosting/test/lagrange/hosting/web/cold_start_snapshot_browser_test.exs` with `lagrange_browser`, S4 failing when the form posts to the sleeping host.
- [ ] 5.3 Hold a waking request up to `hold_ms` (8000 default, 0 off) with at most 32 held per environment, then answer `307` to the same URL or fall back to the snapshot or the page; oracle: `sandbox/FR-332/S1` to S3 in `packages/lagrange_hosting/test/lagrange/hosting/web/cold_start_hold_test.exs` with a fake start of 3 s and one longer than the hold.
- [ ] 5.4 Add `hold_ms` and `snapshot_max_bytes` to the hosting extension's config keys and the hosting usage rules, and a `CHANGELOG.md` entry and `api.snapshot` rows; oracle: `mix gatehouse.api` and `mix gatehouse.surface` pass.

## 6. Products

- [ ] 6.1 Axonn: let a member choose "sleep when idle" in the environment settings (`apps/axonn/lib/axonn/studio/environments.ex`), with text naming what stops with the app (scheduled jobs, webhooks) and the wake; oracle: an Axonn LiveView test that the choice reaches `choose_sleep_when_idle`. Depends on 1.1.
- [ ] 6.2 Axonn: amend its `sandbox/FR-273` (a paid production environment is always running unless its owner chose sleep) and `sandbox/FR-277/S3` (a stored anonymous snapshot may be served while waking) through an Axonn change; oracle: Axonn's `mix openspec.check` passes with the amended text. Depends on 1.1.

## 7. Gates

- [ ] 7.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0.
