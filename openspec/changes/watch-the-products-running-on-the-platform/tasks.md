## 1. Node reporter and identity (`observability/FR-033`)

- [ ] 1.1 Write `observability/FR-033/S1` to `S3` first in `packages/lagrange_observability/test/lagrange/observability/node_reporter_test.exs`, against a local ingest; red with no reporter. Then add `Lagrange.Observability.NodeReporter` under the observability supervisor, started only when the agent's `url` is set (design D1). It sends `RollupReporter`'s finished minute as OTLP sums and histograms, and the 10 s VM gauges (D2). Extend `Telemetry.metrics/0` with GC, reductions, IO, ports, atoms, ETS, Oban job and LiveView metrics. Oracle: a reporter that sends minutes without `service.instance.id` fails S1; one started regardless of the URL fails S2. {tokens: 70000} {tier: standard}
  Verify: `node_reporter_test.exs` S1 to S3 pass; `mix gatehouse.step test_lagrange_observability` green.

## 2. Processes and supervision (`observability/FR-034`)

- [ ] 2.1 Write `observability/FR-034/S1` to `S3` first in `packages/lagrange_observability/test/lagrange/observability/node_reporter/processes_test.exs`; red. Then add the minute top-10 scan with a bounded heap, the system monitor owner, and the supervision reports read from `[:otp, :sasl]` logger events (D3). Measure the scan at 30k processes and write the figure into design D3. Oracle: a scan that copies `:messages` fails S1's no-content check; an uncapped monitor fails S3. {tokens: 60000} {tier: standard}
  Verify: S1 to S3 pass; the measured scan time is under 1% of one scheduler a minute.

## 3. Logs, counts and redaction (`observability/FR-035`)

- [ ] 3.1 Write `observability/FR-035/S1` to `S4` first in `packages/lagrange_observability/test/lagrange/observability/log_handler_test.exs`; red. Then add the `:logger` handler with fingerprint, redaction, a per-fingerprint minute cap, counts at every level and a 500-fingerprint bound (D4), plus `LAGRANGE_OBSERVE_LOG_LEVEL` in `Kernel.config_keys/0`. Oracle: a handler that redacts after truncation can leave a cut token; S3 holds a token at the 2 KB edge. {tokens: 60000} {tier: standard}
  Verify: S1 to S4 pass; the handler adds no message to the caller's mailbox (asserted in the test).

## 4. Spans (`observability/FR-036`)

- [ ] 4.1 Write `observability/FR-036/S1` and `S2` first in `packages/lagrange_engine/test/lagrange/observability/span_aggregator_test.exs` (the engine owns the OTel SDK); red. Then add the span processor ahead of the exporter's filter, with ETS counters, self time, the top 3 and exemplar children (D5), and the ingest's `traces` route in `Ingest` and `Otlp.decode(:traces, ...)`. Oracle: aggregating after the FR-010 filter fails S1. {tokens: 70000} {tier: standard}
  Verify: S1 and S2 pass; `observability/FR-010` scenarios stay green.

## 5. Database (`observability/FR-037`)

- [ ] 5.1 Write `observability/FR-037/S1` and `S2` first in `packages/lagrange_observability/test/lagrange/observability/db_sampler_test.exs`; red. Then add the sampler under the `:global` lock, with read-only queries and a 2 s timeout (D6). Oracle: a sampler on every node fails S1. {tokens: 50000} {tier: standard}
  Verify: S1 and S2 pass against the test cluster, with and without the extension.

## 6. Issues (`observability/FR-038`)

- [ ] 6.1 Write `observability/FR-038/S1` and `S2` first in `packages/lagrange_observability/test/lagrange/observability/issue_test.exs`; red. Then add `Lagrange.Observability.Issue` per contract.yaml, its upsert inside the ingest's batch transaction, and its daily prune (D8). Generate the migration with `mix ash.codegen`. Oracle: an upsert outside the batch transaction double-counts on a resent batch; S1 resends one. {tokens: 50000}
  Verify: S1 and S2 pass; `mix gatehouse.openspec.ash_verify` reports the contract built.

## 7. Console pages (`monitoring-console/FR-014` to `FR-020`)

- [ ] 7.1 Write `monitoring-console/FR-020/S1` to `S3` first in `apps/lagrange_console/test/lagrange_console/problems_test.exs`, with one case per rule of design D7; red. Then add the rule module, pure over minute series. Oracle: a rule set that keeps state across reads fails the "clears after 5 quiet minutes" case once the clock moves. {tokens: 60000} {tier: standard}
  Verify: every D7 rule has a case; S1 to S3 pass.
- [ ] 7.2 Write `monitoring-console/FR-014` and `FR-015` scenarios first in `apps/lagrange_console/test/lagrange_console_web/apps_test.exs` and `node_test.exs`; red. Then add the Apps and Node pages, the Overview's problem count and the nav entries. Oracle: an Apps page sorted by name alone fails FR-014/S1. {tokens: 70000}
  Verify: the scenarios pass; the pages render in the browser against the fixture sources.
- [ ] 7.3 Write `monitoring-console/FR-016` and `FR-017` scenarios first in `hot_paths_test.exs` and `database_test.exs`; red. Then add both pages, with exemplar waterfalls and release marks. Oracle: ranking by total duration instead of self time fails FR-016/S1. {tokens: 70000}
  Verify: the scenarios pass.
- [ ] 7.4 Write `monitoring-console/FR-018` and `FR-019` scenarios first in `errors_test.exs`, `logs_test.exs` and `log_volume_test.exs`; red. Then add the Errors, Logs and Log volume pages. Oracle: marking `new` by last seen fails FR-018/S1. {tokens: 70000}
  Verify: the scenarios pass.

## 8. Hosting

- [ ] 8.1 In `packages/lagrange_host`, have the serve role enroll each served release as an `app` source through `observe.converge` and write `LAGRANGE_OBSERVE_URL` and `LAGRANGE_OBSERVE_TOKEN` into the row's `serve.env` (D1). Add a role test in the role's Molecule-free test. Oracle: a token written to the world-readable env fails the existing mode check of `serve.env`. {tokens: 40000}
  Verify: the role test passes; after a converge of the dev server, the console's Apps page lists `lagrange-console` and `resher` as `healthy` or with their problems.
