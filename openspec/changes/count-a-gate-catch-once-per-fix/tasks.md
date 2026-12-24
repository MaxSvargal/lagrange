## 1. The tree on the event

- [x] 1.1 Write `verification/FR-1184/S4` first in `packages/gatehouse/test/gatehouse/events_test.exs`; red on `main`, where `gate_step` has no `tree`. Then pass the run's tree from `run_with_ledger/3` into `Catches.record/4` and write it on each `gate_step` event. Verify S4 and `verification/FR-1127/S1`. Oracle: an event whose `tree` differs from the ledger's tree for that run fails S4.

## 2. Counting

- [x] 2.1 Write `verification/FR-1184/S1` to `S3` first in `packages/gatehouse/test/gatehouse/report_test.exs`, then count by design D1 and D2 in `Gatehouse.Report`, and add the "fix the flake" proposal. Verify S1 to S3 and `verification/FR-079/S1` to `S3`. Oracle: counting each failed event fails S1; treating a same-tree pass as a catch fails S2; dropping rows with no event fails S3.

## 3. Promotion

- [x] 3.1 Write `verification/FR-1185/S1` and `S2` first in the same file, then add the promotion of design D3. Verify S1, S2 and `verification/FR-079/S1`. Oracle: comparing against the target gate's mean instead of its slowest step's median fails S1 or S2.
- [ ] 3.2 Run `mix gatehouse.report` on this machine's ledger and record under this task, per gate, the five steps with the most catches before and after this change, the steps proposed for promotion and the steps with only flakes. {no-behavior: a reading of the report}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate count-a-gate-catch-once-per-fix --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
