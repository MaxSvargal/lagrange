## 1. Stop

- [x] 1.1 Write `coding-loop/FR-395/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/stop_test.exs` over a loop row, a unit shim and a fixture repository with a run branch; red on `main`. Then add `Lagrange.Loop.Stop`, the `stopped` outcome, and `stop --loop ID [--by] [--reason] [--release]` to `mix lagrange.loop` and its intervention list and usage text. Verify S1 to S5. Oracle: the branch sha and worktree listing are unchanged, and no record is written when the unit stays active.
  Fault-injection: the stop writes its records before confirming the unit is inactive, and then it passes `-D`/removes the worktree.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/stop_test.exs`.

## 2. Hold

- [x] 2.1 Write `coding-loop/FR-396/S1` to `S3` first in the same file; red on `main`. Then add `--hold CHANGE` placing the `change:` hold before the claim is dropped, refused for a change the loop does not run, and `status` text naming what lifts it. Verify S1 to S3. Oracle: after `--hold C --release` two watch ticks start nothing for C; `resume --change C` makes the third start it.
  Fault-injection: the refusal check is removed (FR-396/S3 fails). The hold placed after the claim is dropped has no outcome a single-process test can see; `Stop.record/4` keeps the order.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/stop_test.exs`.

## 3. Not an orphan

- [x] 3.1 Write `coding-loop/FR-397/S1` and `S2` first in the same file; red on `main`. Then make the watch's orphan check skip `stopped` loops and print `stopped`, the actor and the reason in `log` and `status`, and count it in `metrics`. Verify S1, S2. Oracle: no `orphaned` event and no run start for the stopped, held change.
  Fault-injection: the orphan check ignores the `stopped` outcome.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/stop_test.exs`.

## 4. Skill and gates

- [ ] 4.1 Name `stop`, `--release` and `--hold` in the orchestrator skill's loop reference in place of any by-hand unit stop.
  {no-behavior: documentation of the command}
- [ ] 4.2 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-395` to `FR-397` are still this change's. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate stop-one-loop-and-hand-its-change-back --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
