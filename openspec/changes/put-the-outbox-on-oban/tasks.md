## Orchestrator decisions (2026-12-03)

- (a) Follow design D3 and `platform/FR-153`: `retry` and `discard` stay as actions on the receipt and act on its Oban job. `contract.yaml` still lists them as removed; the orchestrator corrects it at landing, the lane does not edit it.
- (b) `effect_runs.completed_at` is renamed to `done_at`; the two are not kept side by side. The effect page's `completed_at` field follows the rename (its one edit).
- (c) `state`, `attempts` and `last_error` become calculations over `oban_jobs` that keep the four states `pending`, `retrying`, `done`, `discarded`, so the effect page, observability health and `SweepNotices` keep working unedited where possible.
- Lane: a receipt with no job left (Oban pruned it after a discard) reads `discarded`; its `retry` enqueues a fresh job with the declared attempt budget, since `Oban.retry_job/2` has nothing to act on.
- Lane: `Lagrange.Resource.Effects.Testing.run_effects/0` now drains the `:effects` queue once (scheduled and retryable jobs staged), one attempt per job, instead of attempting run rows itself.

## 1. Receipt and job

- [x] 1.1 Write `packages/lagrange_kernel/test/lagrange/outbox/receipt_test.exs` first for `platform/FR-152/S1` to `S3`. Verify red: S1 finds `attempts` on the run row.
  Verify: not run (operator mode, the orchestrator runs all checks); S1 asserts no outbox resource stores `attempts`, red while `Run` has the column. S3 sits in a second module of the file tagged `:real_schemas`, so the two jobs hold separate connections. S4 added for the tenant clause of `platform/FR-152`.
- [x] 1.2 Make the job hold attempts and the run a receipt by D1 and D2, keeping the `[:tenant_id, :effect, :key]` identity, with the migration of D4. Update the `platform/FR-021/S3` test to read the job. Verify 1.1 and the existing `platform/FR-021` and `platform/FR-126` tests. Oracle: dropping the receipt lock passes S1 and S2 and fails S3 under concurrent jobs, so S3 runs both jobs at once.
  Verify: not run (operator mode). `Run` loses `state`, `attempts`, `last_error`; `completed_at` is renamed `done_at` (decision b); the three become calculations over the latest `RunEffect` job (decision c, brought forward from 2.2 so health, `SweepNotices` and the page keep reading them). `RunEffect` locks the receipt `FOR UPDATE` in `Ash.transact/2`, exits `:ok` when done, else runs the target and sets `done_at`; a failed attempt commits the target's own writes, as before. Jobs carry `receipt_id`; the worker and the calculations also read a pre-deploy job's `run_id`. Migration `20261203034500` renames the column, appends an open run's `last_error` to each of its jobs with no error, cancels the jobs of operator-discarded runs, and drops the columns and the state index; the snapshot `20261203034501.json` is hand-written (its `hash` is the previous one, `mix ash.codegen --check` regenerates it). `run_due` drains the `:effects` queue once. The `platform/FR-021/S3`, `FR-022/S1` and `FR-026/S1` tests read the job, load `state`, and seed `done_at`.
  Fault-injection: drop `Ash.Query.lock/2` in `RunEffect`. Caught-by: `platform/FR-152/S3` (not run).

## 2. Retry and discard on the job

- [x] 2.1 Write `packages/lagrange_kernel/test/lagrange/outbox/receipt_retry_test.exs` for `platform/FR-153/S1` and `S2` first, calling the receipt's `retry` and `discard` actions. Verify red.
  Verify: not run (operator mode). Red at 1.2's head: `retry` inserts a second job, so S1's one-job read raises, and `discard` leaves the job `retryable`, so S2's cancelled assertion fails.
- [x] 2.2 Point the receipt's `retry` and `discard` at `Oban.retry_job/2` and `Oban.cancel_job/2`, and read `state`, `attempts` and `last_error` from the job, by D3. Leave `effect_run_live.ex` unedited. Verify 2.1 and the admin kit's existing effect page test, and record the outbox and effects line count as `MEASURED`.
  Verify: not run (operator mode). `Lagrange.Outbox.Changes.ActOnJob` replaces `EnqueueAttempt`: after the update it finds the receipt's latest `RunEffect` job and calls `Oban.retry_job/2` or `Oban.cancel_job/2`; a retry with no job left enqueues a fresh one. The calculations landed in 1.2. `effect_run_live.ex` has one edit, `completed_at` to `done_at` (decision b). `OneOf` reads `Ash.Resource.Info.field/2`, so a calculation's `one_of` lists too; its `admin-console/FR-057/S1` test seeds a done receipt by `done_at` and a retrying one by a `retryable` job, and reads the constraint through `field/2`. The `lagrange_kernel.upgrade` rename row to `Outbox.Changes.EnqueueAttempt` is history and stays.
  MEASURED (`wc -l`, tracked files): outbox lib (`outbox.ex` and `outbox/`) 851 lines, was 805 at `98cbdd3dd9`; effects DSL (`lagrange_resource` `effects.ex` and `effects/`) 781, unchanged; total 1632, was 1586.
  Fault-injection: make `ActOnJob` enqueue a fresh job on retry. Caught-by: `platform/FR-153/S1` (one job expected; not run).

## 3. Products and gates

- [ ] 3.1 Take the pin in Reelsberry, then Axonn, and run their effect tests. Verify `mix prepush` in each.
- [ ] 3.2 Run `mix precommit`, `mix openspec.check` and `openspec validate put-the-outbox-on-oban --strict`.
