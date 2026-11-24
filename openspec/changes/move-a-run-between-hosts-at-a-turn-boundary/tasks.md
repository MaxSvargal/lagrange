## 1. Phase 3, the move (target: a run changes host at a boundary and loses no edit)

- [ ] 1.1 Write `coding-loop/FR-844/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/run_move_test.exs` with recording `ssh` scripts for two scratch hosts and a scratch canonical mirror; red with no move. Then add the move at the runner's turn boundary by design D1 and D2. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/run_move_test.exs` green. {tokens: 70000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the source worktree freed before the target's first turn starts
  Caught-by: `coding-loop/FR-844/S2` (no worktree to continue in on `h1`)
- [ ] 1.2 After 1.1, write `coding-loop/FR-847/S1` first in the same file; red with no event. Then emit `run_moved` with its cost split. Verify: the file green. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the ready time left out of the cost
  Caught-by: `coding-loop/FR-847/S1` (the figures do not sum to the wall time)

## 2. Phase 3, balancing and the workstation (target: moves only when they pay, the Mac only when attended)

- [ ] 2.1 After 1.1, write `coding-loop/FR-845/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/run_balance_test.exs` over stub readings and a stub clock; red with no balance rule. Then add the rule of design D3 to the placement module of phase 2. Verify: the file green. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/placement.ex -- the 60 min no-repeat rule removed
  Caught-by: `coding-loop/FR-845/S2` (the case with a move 45 min ago moves)
- [ ] 2.2 After 2.1, write `coding-loop/FR-846/S1` in `packages/lagrange_loop/test/lagrange/loop/placement_test.exs` and `S2` in `run_move_test.exs`; red with no `:workstation` role. Then add the role to `LagrangeHost.Fleet` and the attended filter. Verify: both files green. {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/placement.ex -- the attended filter applied to the loop host instead
  Caught-by: `coding-loop/FR-846/S1`

## 3. Phase 3, visibility (target: the person sees each host's load and each run's moves)

- [ ] 3.1 Write `coding-loop/FR-847/S2` first in `packages/lagrange_loop/test/lagrange/loop/status_hosts_test.exs`; red with no `--hosts`. Then add it from the placement readings. Verify: the file green. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- free gate seats printed from the loop host for every host
  Caught-by: `coding-loop/FR-847/S2`

## 4. Gates and measurement

- [ ] 4.1 Run `mix gatehouse.step proposal_checks`, `mix openspec.check` and `openspec validate move-a-run-between-hosts-at-a-turn-boundary --strict`. Verify each exits 0. {tokens: 6000} {no-behavior: gate runs; no logic}
- [ ] 4.2 {person: person/001-turn-moves-on-for-one-product-and-measure.md} With moves on for one product for two days, record in design.md, `## Evidence`, with `MEASURED <date>`: the cost of each move split by step, cold against warm-slot starts, moves per run, and turn wall time before and after a move. Oracle: a median warm move over 480 s, or a run moved twice within 2 h, is a finding against D2 or D3. {after: 2.1} {tokens: 8000} {no-behavior: a measurement; no logic}
