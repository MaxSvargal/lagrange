## 1. Behaviour

- [ ] 1.1 Write `coding-loop/FR-10024/S1` in `packages/gatehouse_openspec/test/gatehouse/open_spec/carried_test.exs`, red on the base, then drop the no-task arm of `Carried.landed/2`. Fault-injection plan: restore `left != [] or (ids == [] and not ticked?)`; S1 fails. {tokens: 20000} {tier: standard}
  Verify: `mix test test/gatehouse/open_spec/carried_test.exs` in `packages/gatehouse_openspec` green.
- [ ] 1.2 Write `coding-loop/FR-10025/S1` in `packages/lagrange_loop/test/lagrange/loop/main_repair_test.exs` and `S2` in `packages/lagrange_loop/test/lagrange/loop/runner_task_gate_test.exs`, red on the base, then drop `contract.yaml` from `MainRepair.files/1` and gate the gaming verdict of `Runner.judge/8` on `figures.edited`. Fault-injection plan: put the `contract.yaml` back, S1 fails; drop `and figures.edited`, S2 fails. {tokens: 30000} {tier: standard}
  Verify: both test files in `packages/lagrange_loop` green on the gate seat.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate count-only-agent-work-in-gaming-and-carried-refusals --strict` and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
