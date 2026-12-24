## 1. Checks below coders (target: no coder turn queues behind a check for CPU)

Owner, 2026-12-05 (translated): "Agents' work and their local tests come first; they run only the tests they consider necessary for their task, and only light checks. That already works, it needs to be recorded." The owner also finds the load on 217 too high for its hardware.

- [ ] 1.1 Write `loop-host/FR-1551/S1` first in `packages/lagrange_host/test/loop_host_checks_slice_test.exs`; it is red on the base, which renders the check slices at weight 1000 and no checks slice. Then render `lagrange-checks.slice`, lower `prepush.slice` and `heavy.slice`, raise `lagrange-runs.slice`, and start gates in the checks slice at nice 10 (design D1, D2). {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_checks_slice_test.exs` green on the gate host.
  Fault-injection plan: (a) keep weight 1000 on `heavy.slice`: S1 reads it; (b) drop the quota: S1 finds no `CPUQuota`.

## 2. Gates and measurement

- [ ] 2.1 Run `mix openspec.check`. Verify it exits 0. {after: 1.1} {no-behavior: gate runs} {tokens: 4000} {tier: standard}
- [ ] 2.2 After a day on 217, sum `turn_waiting` seconds with source load. Verify under 600 s, against 16,739 s on 2026-12-04. {after: 2.1} {no-behavior: measurement} {tokens: 4000} {tier: standard}
