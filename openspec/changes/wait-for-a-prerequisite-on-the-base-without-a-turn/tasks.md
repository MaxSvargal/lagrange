## 1. Prerequisites on the base

- [ ] 1.1 Write `coding-loop/FR-713/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/base_prerequisite_test.exs` over a repository whose base lacks the prerequisite and a worktree that has it; S1 and S3 are red on the base. Then read prerequisites with the base head in `Lagrange.Loop.Tasks`, add `{after: NAME#ID}` to `Lagrange.Loop.Schedule` and `Gatehouse.OpenSpec.Ready`, and resolve leading numbers. Oracle: a picker that reads the worktree starts the task of S1. {tokens: 80000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/base_prerequisite_test.exs test/lagrange/loop/task_order_test.exs` green, S1 and S3 red on the base.

## 2. Withdraw a run that names an unmet prerequisite

- [ ] 2.1 After 1.1, write `coding-loop/FR-714/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/prerequisite_withdraw_test.exs`, then withdraw such runs with cause `dependency` in `Lagrange.Loop.Runner` and name the prerequisite in the wait line. Oracle: a withdrawal that counts in the breaker window holds the stream in S2. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/prerequisite_withdraw_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, count on the RESHER and Lagrange watches the runs of the last 72 h withdrawn or parked for an unmet prerequisite, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the query are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate wait-for-a-prerequisite-on-the-base-without-a-turn --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
