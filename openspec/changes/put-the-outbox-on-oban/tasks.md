## Orchestrator decisions (2026-12-03)

- (a) Follow design D3 and `platform/FR-153`: `retry` and `discard` stay as actions on the receipt and act on its Oban job. `contract.yaml` still lists them as removed; the orchestrator corrects it at landing, the lane does not edit it.
- (b) `effect_runs.completed_at` is renamed to `done_at`; the two are not kept side by side. The effect page's `completed_at` field follows the rename (its one edit).
- (c) `state`, `attempts` and `last_error` become calculations over `oban_jobs` that keep the four states `pending`, `retrying`, `done`, `discarded`, so the effect page, observability health and `SweepNotices` keep working unedited where possible.
- Lane: a receipt with no job left (Oban pruned it after a discard) reads `discarded`; its `retry` enqueues a fresh job with the declared attempt budget, since `Oban.retry_job/2` has nothing to act on.
- Lane: `Lagrange.Resource.Effects.Testing.run_effects/0` now drains the `:effects` queue once (scheduled and retryable jobs staged), one attempt per job, instead of attempting run rows itself.

## 1. Receipt and job

- [x] 1.1 Write `packages/lagrange_kernel/test/lagrange/outbox/receipt_test.exs` first for `platform/FR-152/S1` to `S3`. Verify red: S1 finds `attempts` on the run row.
  Verify: not run (operator mode, the orchestrator runs all checks); S1 asserts no outbox resource stores `attempts`, red while `Run` has the column. S3 sits in a second module of the file tagged `:real_schemas`, so the two jobs hold separate connections. S4 added for the tenant clause of `platform/FR-152`.
- [ ] 1.2 Make the job hold attempts and the run a receipt by D1 and D2, keeping the `[:tenant_id, :effect, :key]` identity, with the migration of D4. Update the `platform/FR-021/S3` test to read the job. Verify 1.1 and the existing `platform/FR-021` and `platform/FR-126` tests. Oracle: dropping the receipt lock passes S1 and S2 and fails S3 under concurrent jobs, so S3 runs both jobs at once.

## 2. Retry and discard on the job

- [ ] 2.1 Write `packages/lagrange_kernel/test/lagrange/outbox/receipt_retry_test.exs` for `platform/FR-153/S1` and `S2` first, calling the receipt's `retry` and `discard` actions. Verify red.
- [ ] 2.2 Point the receipt's `retry` and `discard` at `Oban.retry_job/2` and `Oban.cancel_job/2`, and read `state`, `attempts` and `last_error` from the job, by D3. Leave `effect_run_live.ex` unedited. Verify 2.1 and the admin kit's existing effect page test, and record the outbox and effects line count as `MEASURED`.

## 3. Products and gates

- [ ] 3.1 Take the pin in Reelsberry, then Axonn, and run their effect tests. Verify `mix prepush` in each.
- [ ] 3.2 Run `mix precommit`, `mix openspec.check` and `openspec validate put-the-outbox-on-oban --strict`.
