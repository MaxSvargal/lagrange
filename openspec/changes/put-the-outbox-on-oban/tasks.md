## 1. Receipt and job

- [ ] 1.1 Write `packages/lagrange_kernel/test/lagrange/outbox/receipt_test.exs` first for `platform/FR-152/S1` to `S3`. Verify red: S1 finds `attempts` on the run row.
- [ ] 1.2 Make the job hold attempts and the run a receipt by D1 and D2, with the migration of D4. Verify 1.1 and the existing `platform/FR-021` tests. Oracle: dropping the receipt lock passes S1 and S2 and fails S3 under concurrent jobs, so S3 runs both jobs at once.

## 2. Operator page

- [ ] 2.1 Write `packages/lagrange_admin_kit/test/lagrange_admin_web/live/effect_run_live_test.exs` cases for `platform/FR-153/S1` and `S2` first. Verify red.
- [ ] 2.2 Rewrite the page over Oban jobs by D3 and remove the run's `retry` and `discard` actions. Verify 2.1, and record the outbox and effects line count as `MEASURED`.

## 3. Products and gates

- [ ] 3.1 Take the pin in Reelsberry, then Axonn, and run their effect tests. Verify `mix prepush` in each.
- [ ] 3.2 Run `mix precommit`, `mix openspec.check` and `openspec validate put-the-outbox-on-oban --strict`.
