## 1. Causes and rows (ship now)

- [x] 1.1 Pass `return_errors?: true` in `StageLease.bulk_records/3` and return the bulk result's errors; verify `engine/FR-549/S1`; oracle: on `main` the same test's warning reads "no errors were produced".
  Verify: `cd packages/lagrange_engine && mix test test/lagrange/engine/stage_lease_test.exs` passes; `engine/FR-549/S1` at :273 reads the raised `Ash.Error.Invalid` that `StageLeases.guarded/2` logs, naming `Lagrange.Engine.Run.renew_stage_lease` and the refused id.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/stage_lease.ex -- set `return_errors?: false` in bulk_records/3
  Caught-by: packages/lagrange_engine/test/lagrange/engine/stage_lease_test.exs:273 -- "a renew the action refuses names the action and the cause"
- [x] 1.2 Add `Lagrange.Engine.Changes.ReplaceNul` to `RunEvent.emit` and the manifest action; verify `engine/FR-550/S1`, `S2` and the property `S3`; oracle: on `main` S1 fails with Postgres `22P05`.
  Verify: `cd packages/lagrange_engine && mix test test/lagrange/engine/nul_safe_storage_test.exs test/lagrange/engine/nul_safe_storage_property_test.exs` passes; S1 at :35 and S2 at :49 of the first file, S3 at :13 of the property file.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/run_event.ex -- deleted the `ReplaceNul` change from the `:emit` action
  Caught-by: packages/lagrange_engine/test/lagrange/engine/nul_safe_storage_test.exs:35 -- "a transcript line holding NUL is stored with U+FFFD, and the next seq follows"

- [x] 1.3 Send `RunFeed.start/3`'s catch-up events through `deliver/2`; verify `web-shell/FR-412/S1`–`S3` with a run that writes between the read and the subscription; oracle: on `main` S1's `handle_feed/2` never receives events 8 and 9.
  Order (design D7): lands before `split-the-core-from-the-agent-studio` task 3.1 moves `RunFeed`. If that move has landed, stop, write an SCR moving `web-shell/FR-412` to Axonn's tree, and go on with the other tasks.
- [ ] 1.4 Before `split-the-core-from-the-agent-studio` task 1.3 writes its REMOVED deltas, confirm that `ops/moved.tsv` lists `test/lagrange_web/shell/live/run_feed_catch_up_test.exs` beside `run_feed.ex` and that `web-shell/FR-412` is among the REMOVED requirements; verify `openspec validate split-the-core-from-the-agent-studio --strict` and that `mix openspec.check` names no scenario of FR-412 as held by a missing file; oracle: a move list without the test leaves FR-412 held by a file that no longer exists, which `mix openspec.check` reports.

## 2. Alerts resolve by declaration

- [x] 2.1 Add `resolves` to `Alert` with its migration and backfill, and declare it at the three `fire_alert!` callers; verify `observability/FR-012/S3`; oracle: a fire without `resolves` raises.
  Verify: `cd packages/lagrange_observability && mix test test/lagrange/observability/alert_resolution_test.exs` 4 of 4; S3 at :38; the refusal at :49; migration `20261104211800_add_alert_resolves.exs` backfills and sets the column not null; the callers in `objectives.ex`, `outage_notice.ex` (twice) and `stranded_sandboxes.ex` each declare `resolves`.
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/alert.ex -- `resolves` set to `allow_nil?(true)`; also the `:notices` read without `resolves == :notice`, caught at :38
  Caught-by: packages/lagrange_observability/test/lagrange/observability/alert_resolution_test.exs:49 -- "a fire that does not say how it resolves is refused"
- [x] 2.2 Add the notice sweep worker and delete `OutageNotice.settle/1`; verify `observability/FR-012/S1`, `S2` and `outage_notice_test.exs`; oracle: with the sweep disabled S1 fails.
  Verify: `cd packages/lagrange_observability && mix test test/lagrange/observability/alert_resolution_test.exs` 4 of 4, S1 at :16, S2 at :29; `cd packages/lagrange_hosting && mix test test/lagrange/hosting/outage_notice_test.exs` 1 of 1; `OutageNotice` keeps no `settle/1`, and `Lagrange.Observability.Kernel.crontab/0` runs `SweepNotices` each minute.
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/workers/sweep_notices.ex -- sweep/1 resolves no notice (a `false` filter on its comprehension); outage_notice_test.exs fails as well
  Caught-by: packages/lagrange_observability/test/lagrange/observability/alert_resolution_test.exs:16 -- "a notice whose notification went out resolves, and is not sent again"

## 3. Reconciliation scope

- [x] 3.1 Cover the browser sandbox, the real orphan and the two-product host in `reconcile_test.exs`; verify `hosting/FR-001/S1`–`S3`; oracle: with `BrowserSandbox` set back to listed, S1 fails.

## 4. The deploy reads its logs

- [x] 4.1 Read the journal after `host.status` in `mix host.deploy` and exit 3 on unaccepted lines; verify `deployment/FR-221/S1`–`S3` against a recorded journal fixture; oracle: the fixture with the latin1 line exits 3.
  Verify: `cd packages/lagrange_host && mix test test/host_deploy_logs_test.exs` 4 of 4; S1 at :55 exits 3 on `fixtures/journal/locale_warning.jsonl`, S2 at :70 prints the window, S3 at :80 counts the accepted line.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.deploy.ex -- logs/4 reports an unaccepted line as "warn" instead of "fail"
  Caught-by: packages/lagrange_host/test/host_deploy_logs_test.exs:55 -- "a warning after the cutover exits 3, naming the line and its unit"
- [x] 4.2 Load `ops/host_accepted_logs.tsv` and refuse a row without a reason; verify `deployment/FR-221/S4`.
- [x] 4.3 Add the release query that answers the stranded counts and the firing alerts, and read it at the end of the window in `mix host.deploy`; verify `deployment/FR-223/S1` to `S4` against a stub release answer; oracle: on `main` the S1 fixture exits 0.
  Verify: `cd packages/lagrange_host && mix test test/host_deploy_health_test.exs test/host_health_script_test.exs test/host_deploy_logs_test.exs test/host_report_test.exs test/host_cohost_test.exs:997` 26 of 26; S1 at :69, S2 at :82, S3 at :93, S4 at :104 against a stub answer; the script test proves `host-health.sh` asks the slot `current` names, on that slot's node and port mapper, and that each of its four questions parses as Elixir.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/health.ex -- sandbox_items/2 keeps a count only when it is above 1
  Caught-by: packages/lagrange_host/test/host_deploy_health_test.exs:69 -- "a record failed by the host exits 3, naming it and the command that lists it"
- [ ] 4.4 Prove `priv/bin/host-health.sh` on a host: its counts on a serving slot with one host-cause failure, one tenant-cause failure and one firing alert, and each listing; verify a cohost Molecule run or a staging deploy's summary names the one failure and the alert; oracle: a tenant-cause record counted fails S4 there.
  held: needs a real host or Molecule, which this lane does not run (design D2b).

## 5. Gate rules

- [x] 5.1 Add the bulk-errors source rule; verify `engine/FR-549/S2`; oracle: it fails on `main`'s `stage_lease.ex`.
- [x] 5.2 Add the alert-resolution source rule; verify `observability/FR-012/S4`; oracle: it fails on a fixture `fire_alert!` with no `resolves:`.
- [x] 5.3 Add the unlisted-sandbox source rule; verify `hosting/FR-001/S4`; oracle: it fails on `browser_sandbox.ex` with `listed: false` removed.

## 6. Later

- [ ] 6.3 Hand Axonn the removal of its `tracked/1` run re-read as a change in Axonn's tree after its pin carries 1.3; verify the addressee scenario of Axonn 897448d92 still passes.

- [ ] 6.1 Read the host's traces after cutover once a host trace store is named, under a follow-up change.
- [ ] 6.2 Propose `listed: false` as ex_sandbox's default to FoundryStack/ex_sandbox; when it lands, the unlisted-sandbox rule checks for `listed: true` outside `provision.ex` instead.
