## 1. Stop

- [ ] 1.1.1 Write `coding-loop/FR-395/S1` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/stop_test.exs` over a loop row, a unit shim and a fixture repository with a run branch; red on `main`. Then add `Lagrange.Loop.Stop`, the `stopped` outcome, and `stop --loop ID [--by] [--reason]` to `mix lagrange.loop` and its intervention list and usage text. Verify S1 and S4. Oracle: the branch sha and worktree listing are unchanged after the stop.
  Fault-injection: the stop passes `-D` to the branch or removes the worktree.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/stop_test.exs`.
- [ ] 1.1.2 After 1.1.1, write `coding-loop/FR-395/S5` first in the same file, with the unit shim staying active; red on `main`. Then make `Lagrange.Loop.Stop` confirm the unit is inactive before it writes the outcome or the `intervention` event, and exit 1 naming the unit when it is not. Verify S5 and that S1 and S4 still pass. Oracle: no record is written when the unit stays active.
  Fault-injection: the stop writes its records before confirming the unit is inactive.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/stop_test.exs`.
- [ ] 1.1.3 After 1.1.2, write `coding-loop/FR-395/S2` and `S3` first in the same file; red on `main`. Then add `--release` to `stop`: the claim stays without it and is dropped with it, only after the unit is confirmed inactive. Verify S2, S3 and that S5 still keeps the claim with `--release`. Oracle: the branch keeps its commits after `--release`.
  Fault-injection: `--release` drops the claim before the unit is confirmed inactive.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/stop_test.exs`.

## 2. Hold

- [ ] 2.1 Write `coding-loop/FR-396/S1` to `S3` first in the same file; red on `main`. Then add `--hold CHANGE` placing the `change:` hold before the claim is dropped, refused for a change the loop does not run, and `status` text naming what lifts it. Verify S1 to S3. Oracle: after `--hold C --release` two watch ticks start nothing for C; `resume --change C` makes the third start it.
  Fault-injection: the hold is placed after the claim is dropped, and the refusal check is removed.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/stop_test.exs`.

## 3. Not an orphan

- [ ] 3.1.1 Write `coding-loop/FR-397/S1` first in the same file; red on `main`. Then make the watch's orphan check skip `stopped` loops. Verify S1. Oracle: no `orphaned` event and no run start for the stopped, held change.
  Fault-injection: the orphan check ignores the `stopped` outcome.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/stop_test.exs`.
- [ ] 3.1.2 After 3.1.1, write `coding-loop/FR-397/S2` first in the same file; red on `main`. Then print `stopped`, the actor and the reason in `log` and `status`, and count the stop in `metrics`. Verify S2. Oracle: the day `metrics --days 1 --json` reports counts the intervention and is not `unattended`.
  Fault-injection: `metrics` leaves the `stop` intervention out of the day's count.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/stop_test.exs`.

## 4. Skill and gates

- [ ] 4.1 Name `stop`, `--release` and `--hold` in the orchestrator skill's loop reference in place of any by-hand unit stop.
  {no-behavior: documentation of the command}
- [ ] 4.2 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-395` to `FR-397` are still this change's. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate stop-one-loop-and-hand-its-change-back --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
