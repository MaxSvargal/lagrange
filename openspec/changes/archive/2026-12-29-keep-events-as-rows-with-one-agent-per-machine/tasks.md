## 1. Events as rows (`observability/FR-025`, `FR-026`)

- [x] 1.1 Write `observability/FR-025/S1` to `S4` first in `packages/lagrange_observability/test/lagrange/observability/event_rows_test.exs`; red with no events table. Then add `Lagrange.Observability.Event` with its migration, `(kind, at)` and `(repo, kind, at)` indexes, `:prune` action on an AshOban schedule and `Config.event_retention_days/0` (400), and make `Ingest` write a batch's events in its transaction on the kept and the late path (design D1, D2). Verify S1 to S4. Oracle: an identity on `(source_id, seq, index)` instead of the event id writes 6 rows in S1. {tokens: 60000}
  Verify: `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/event_rows_test.exs test/lagrange/observability/ingest_test.exs` (all pass).
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/events.ex -- the event id is new on every insert, so a replayed envelope writes a second row
  Caught-by: packages/lagrange_observability/test/lagrange/observability/event_rows_test.exs -- "a replayed batch writes no duplicate events"
- [x] 1.2 After 1.1, write `observability/FR-026/S1` and `S2` first in `packages/lagrange_observability/test/lagrange/observability/records_test.exs`; red while `Records` reads batches. Then make `Records.events/3` (optional repo) and the event half of `counts/1` select event rows, and pass the console scope down from `LagrangeConsole.Reads.events/3` (design D3). Verify S1 and S2. Oracle: a read joined to batches answers 0 for the 10-day-old runs in S2. {tokens: 35000}
  Verify: `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/records_test.exs` (all pass), and `EXPLAIN` in S1 names the `(kind, at)` index.
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/records.ex -- the event half of counts/1 reads only the raw retention of 7 days
  Caught-by: packages/lagrange_observability/test/lagrange/observability/records_test.exs -- "counts reach past the raw retention"

## 2. Agent (`observability/FR-027` to `FR-030`, `FR-032`)

- [x] 2.1 Write `observability/FR-029/S1` first in `packages/lagrange_observability/test/lagrange/observability/agent_files_test.exs`; red with one `--events`. Then make `--events` repeatable with a position per file keyed by its path hash, one host sample per interval, and `--launchd` printing every file (design D6). Verify S1 and the existing `agent_test.exs`. Oracle: a position shared by both files sends RESHER's row twice or not at all. {tokens: 35000}
  Verify: `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/agent_files_test.exs test/lagrange/observability/agent_test.exs` (all pass).
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/agent.ex -- only the first events file is forwarded
  Caught-by: packages/lagrange_observability/test/lagrange/observability/agent_files_test.exs -- "two repositories on one machine are one source"
- [x] 2.2 After 2.1, write `observability/FR-027/S1` to `S3` first in `packages/lagrange_observability/test/lagrange/observability/agent_summary_test.exs` with rows written by `Gatehouse.Catches.record/4`'s shape; red with every row forwarded. Then group rows by `(repo, source, at)`, hold green rows until the group's `gate_run` or 60 s, emit one `gate_steps` record with a member-derived id, and advance the offset only past emitted rows (design D4). Verify S1 to S3. Oracle: advancing the offset past held rows loses the first 10 steps in S3. {tokens: 50000}
  Verify: `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/agent_summary_test.exs` (all pass).
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/agent.ex -- the offset advances past the held rows
  Caught-by: packages/lagrange_observability/test/lagrange/observability/agent_summary_test.exs -- "a run cut by the read is summarized once"
- [x] 2.3 After 2.2, write `observability/FR-028/S1` to `S3` first in `packages/lagrange_observability/test/lagrange/observability/agent_backfill_test.exs`; red with a new file read from its start. Then add the live start scan, the per-file backfill cursor, `--backfill-rate` (1,000), the half-cap hold and the upgrade backfill, and report `lagrange.agent.backfill_rows` (design D5). Verify S1 to S3. Oracle: backfill sent before live rows puts old rows in the first batch of S1. {tokens: 50000}
  Verify: `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/agent_backfill_test.exs` (all pass).
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/agent.ex -- a file's backfill is sent before its live rows
  Caught-by: packages/lagrange_observability/test/lagrange/observability/agent_backfill_test.exs -- "pages fill before the history is sent"
- [x] 2.4 Write `observability/FR-030/S1` and `S2` first in `packages/lagrange_observability/test/lagrange/observability/ingest_gzip_test.exs` and `S3` in `agent_test.exs`; red with plain bodies only. Then send with `compress_body: true`, resend plain on 415, and inflate in `Ingest` with a limit-bounded stream, passing `/observe/v1` raw through the parsers (design D7). Verify S1 to S3. Oracle: the limit checked on the compressed size accepts S2's body. {tokens: 40000}
  Verify: `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/ingest_gzip_test.exs test/lagrange/observability/agent_test.exs` (all pass).
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/ingest.ex -- the inflated size is not held to the limit
  Caught-by: packages/lagrange_observability/test/lagrange/observability/ingest_gzip_test.exs -- "a body that inflates past the limit is refused"
- [x] 2.5 Write `observability/FR-032/S1` first in `packages/lagrange_observability/test/lagrange/observability/agent_memory_alarm_test.exs` with an alarm seam; red with the watermark at 1.0. Then set the watermark from `--memory-alarm` (0.9), add `system.memory.alarm` to each sample, and log alarm changes only (design D9). Verify S1. Oracle: logging on every raised sample gives two raise lines. {tokens: 20000}
  Verify: `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/agent_memory_alarm_test.exs` (all pass).
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/agent.ex -- every raised sample logs a raise
  Caught-by: packages/lagrange_observability/test/lagrange/observability/agent_memory_alarm_test.exs -- "a raised alarm is a metric"

## 3. Ingest log and source merge (`observability/FR-031`, `FR-029`)

- [x] 3.1 After 1.1, write `observability/FR-031/S1` first in `packages/lagrange_observability/test/lagrange/observability/ingest_log_test.exs` with `ExUnit.CaptureLog` at `:debug`; red while Ecto logs the payload. Then log one line per batch and write batches and events with `log: false` (design D8). Verify S1. Oracle: `log: false` on the batch insert only leaves the marker in the events insert's parameters. {tokens: 15000}
  Verify: `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/ingest_log_test.exs` (all pass).
  Verified: 13 passed on 2026-12-29.
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/ingest.ex:66 -- the ingest process kept the debug level
  Caught-by: packages/lagrange_observability/test/lagrange/observability/ingest_log_test.exs:13 -- "a debug log holds no payload"
- [x] 3.2 After 1.1, write `observability/FR-029/S2` first in `packages/lagrange_observability/test/lagrange/observability/merge_source_test.exs`; red with no merge. Then add `Lagrange.Observability.merge_source/2` and the release op `observe.merge FROM TO` (design D6 step 3). Verify S2 and that a second run answers ok. Oracle: a merge that moves rows without the conflict skip fails on the 10 shared events. {tokens: 25000}
  Verify: `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/merge_source_test.exs` (all pass).
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/observability.ex -- the merge inserts without the conflict skip
  Caught-by: packages/lagrange_observability/test/lagrange/observability/merge_source_test.exs -- "a per-product source merges into the machine's"

## 4. Host role

- [x] 4.1 After 2.1 and 3.2, move the observe agent out of the `alerting` role into a machine-level `observe` role in `packages/lagrange_host`: one unit, one env file, one source per inventory host, `--events` from `lagrange_observe_events_files` gathered from the loop and product roles; remove a product's per-product unit; run `observe.merge <host>-<product> <host>` once per removed unit (design D6). Verify with the role's Molecule scenario that a host with two products renders one unit with two `--events` and no per-product unit. {tokens: 40000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test` (all pass) and the role's Molecule `converge` and `idempotence` pass.
  Verified: not run in this lane (operator mode, no-check); the Molecule `observe` scenario and `mix test` run at the gates on the check host
  Fault-injection: packages/lagrange_host/priv/ansible/roles/roles.exs:44 -- the `observe` role left out of the loop play (2026-12-29); the unit and its `--events` need the Molecule scenario
  Caught-by: packages/lagrange_host/test/host_plays_test.exs:177 -- "the loop play lists the loop roles, the kernel facilities and swap of confinement alone, no firewall", the role was missing from the list

## 5. Console (`monitoring-console/FR-012`, `FR-013`)

- [x] 5.1 After 1.2, 2.2 and `record-the-delivery-figures-the-console-reads` task 3.1, write `monitoring-console/FR-012/S1` to `S3` first in `apps/lagrange_console/test/lagrange_console_web/gates_test.exs` and `delivery_test.exs`; red while `LagrangeConsole.GateSteps` reads rows only. Then expand `gate_steps` entries in `GateSteps.build/2` and Delivery's compile time per the D4 table, read `gate_steps` too in `GatesLive`, and add the kind to `LagrangeConsole.Catalog`. Verify S1 to S3. Oracle: summary entries left out of a step's runs read 5 runs and a 100 % failure share for `credo` in S1. {tokens: 45000}
  Verify: `cd apps/lagrange_console && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_console_web/gates_test.exs test/lagrange_console_web/delivery_test.exs` (all pass).
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/records.ex -- gate_steps summary entries are left out of the steps read
  Caught-by: apps/lagrange_console/test/lagrange_console_web/gates_test.exs -- "a summary entry of several runs counts as that many"
- [x] 5.2 After 2.5, write `monitoring-console/FR-013/S1` first in `apps/lagrange_console/test/lagrange_console_web/machines_test.exs`; red with no mark. Then mark the tab and row from the latest `system.memory.alarm` and shade raised spans on the memory chart from the series' max. Verify S1. Oracle: shading from the series mean drops a 20-minute span inside an hour point. {tokens: 25000}
  Verify: `cd apps/lagrange_console && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_console_web/machines_test.exs` (all pass).
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
  Fault-injection: apps/lagrange_console/lib/lagrange_console/figures.ex -- a raised point opens no span
  Caught-by: apps/lagrange_console/test/lagrange_console_web/machines_test.exs -- "a span raised inside an hour point is shaded from its max"

## 6. Prove

- [x] 6.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate keep-events-as-rows-with-one-agent-per-machine --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
