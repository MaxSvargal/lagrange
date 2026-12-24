## 1. Text steps before the commit (target: zero full checks red on text steps only)

- [ ] 1.1 Write `coding-loop/FR-2029/S1` first in `packages/lagrange_loop/test/lagrange/loop/runner_task_lint_test.exs` with a turn that leaves a task record without its ledger lines; S1 is red on the base, which commits and finds it in the full check. Then run the text steps on the turn's files before the commit and send a finding back to the same turn (design D1, D2). {tokens: 25000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_task_lint_test.exs` green on the gate host.
  Fault-injection plan: (a) skip the lint: S1 finds the commit made with the finding; (b) run the lint on every file: S1's bound of 10 s is exceeded on the fixture tree.

## 2. Gates and measurement

- [ ] 2.1 Run `mix openspec.check`. Verify it exits 0. {after: 1.1} {no-behavior: gate runs} {tokens: 4000} {tier: standard}
- [ ] 2.2 After a day on 217, count full per-task checks red only on text steps. Verify under 3, against 23 on 2026-12-04. {after: 2.1} {no-behavior: measurement} {tokens: 4000} {tier: standard}
