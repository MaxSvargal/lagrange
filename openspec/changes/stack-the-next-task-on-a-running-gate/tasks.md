## 1. The stack

- [ ] 1.1 Write `coding-loop/FR-2117/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/stacked_task_test.exs` with a fake gate that holds its verdict; S1 is red on the base, which waits for the verdict. Then let `packages/lagrange_loop/lib/lagrange/loop/runner.ex` start an independent ready task on a gated commit, with the independence test in `schedule.ex`. Fault-injection plan: test write/write overlap only (caught by S2); no depth bound (caught by S3). {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stacked_task_test.exs` green.

## 2. Red under a stack

- [ ] 2.1 {after: 1.1} Write `coding-loop/FR-2118/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/stacked_red_test.exs` with temporary git repositories; S1 is red until the rebase exists. Then add the fix-first order, the rebase and regate, the stacked ref and the in-order landing limit. Fault-injection plan: drop the stacked ref on conflict (caught by S2); land a green commit above a gating one (caught by S3). {tokens: 70000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stacked_red_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 {no-behavior: a measurement} Before 1.1 lands and 7 days after 2.1 lands, record the `gate_wait` idle slot-minutes of `mix lagrange.loop metrics` as `MEASURED <date>` in `docs/agents/measurements.md`. Verify: both figures and the command are written there. {tokens: 10000} {tier: standard}
- [ ] 3.2 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate stack-the-next-task-on-a-running-gate --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
