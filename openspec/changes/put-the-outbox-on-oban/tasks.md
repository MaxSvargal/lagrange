## 1. Receipt and job

- [ ] 1.1 Write `packages/lagrange_kernel/test/lagrange/outbox/receipt_test.exs` first for `platform/FR-152/S1` to `S3`. Verify red: S1 finds `attempts` on the run row.
- [ ] 1.2 Make the job hold attempts and the run a receipt by D1 and D2, keeping the `[:tenant_id, :effect, :key]` identity, with the migration of D4. Update the `platform/FR-021/S3` test to read the job. Verify 1.1 and the existing `platform/FR-021` and `platform/FR-126` tests. Oracle: dropping the receipt lock passes S1 and S2 and fails S3 under concurrent jobs, so S3 runs both jobs at once.

## 2. Retry and discard on the job

- [ ] 2.1 Write `packages/lagrange_kernel/test/lagrange/outbox/receipt_retry_test.exs` for `platform/FR-153/S1` and `S2` first, calling the receipt's `retry` and `discard` actions. Verify red.
- [ ] 2.2 Point the receipt's `retry` and `discard` at `Oban.retry_job/2` and `Oban.cancel_job/2`, and read `state`, `attempts` and `last_error` from the job, by D3. Leave `effect_run_live.ex` unedited. Verify 2.1 and the admin kit's existing effect page test, and record the outbox and effects line count as `MEASURED`.

## 3. Products and gates

- [ ] 3.1 Take the pin in Reelsberry, then Axonn, and run their effect tests. Verify `mix prepush` in each.
- [ ] 3.2 Run `mix precommit`, `mix openspec.check` and `openspec validate put-the-outbox-on-oban --strict`.
