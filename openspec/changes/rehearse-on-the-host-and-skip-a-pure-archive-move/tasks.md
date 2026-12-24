## 1. Lock fallback (`coding-loop/FR-655`)

- [ ] 1.1 Write `coding-loop/FR-655/S1` to `S3` first in `packages/lagrange_loop/test/mix/tasks/lagrange_loop_rehearse_fallback_test.exs`, with a stub preflight that returns a lock finding and a stub `ssh` that records its arguments; red on the base. Then tag lock findings in `Lagrange.Loop.Preflight` (design D1) and add the fallback and `rehearse_on:` to the `rehearse` command (design D2). Verify the new test and the existing rehearse tests. Oracle: dropping the tag check makes S2 run SSH and fail. {tokens: 40000} {tier: standard}

## 2. Pure archive move (`coding-loop/FR-656`)

- [ ] 2.1 Write `coding-loop/FR-656/S1` and `S2` first in `ops/test/loop_rehearsal_pure_move_test.exs` over a git fixture with an `R100` archive rename and with a rename plus a `tasks.md` edit; red on the base. Then filter pure moves in `Ops.LoopRehearsal.pending/2` and the step's judgment (design D3). Verify the new test and `ops/test/loop_rehearsal*`. Oracle: treating a rename at similarity 90 as pure fails S2. {tokens: 35000} {tier: standard}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate rehearse-on-the-host-and-skip-a-pure-archive-move --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
