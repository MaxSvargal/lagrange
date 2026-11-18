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

- [x] 4.1 Name `stop`, `--release` and `--hold` in the orchestrator skill's loop reference in place of any by-hand unit stop.
  {no-behavior: documentation of the command}
- [x] 4.2 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-395` to `FR-397` are still this change's. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate stop-one-loop-and-hand-its-change-back --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
  Verify: `id_next coding-loop --peek` prints FR-549 and FR-395 to FR-397 head only this change's requirements; on land/1118c at 4a271b0e3 `mix precommit` exit 0 (green, tree e1df8da60157), `mix gatehouse.openspec.ids` 0 collisions, `mix gatehouse.openspec.check` clean, `openspec validate --strict` valid.

## 5. Each subcommand takes only its own switches

- [x] 5.1 Write `coding-loop/FR-437/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/switches_test.exs`; red on `main`. Then give `mix lagrange.loop` one table of the switches each subcommand takes, checked before any intervention, act or command runs, and refuse an unknown, foreign or mistyped switch with exit 1 naming the switch, the subcommand and its switches. Verify S1, S2, and that every existing caller in `packages/lagrange_loop/test` and the orchestrator skill still parses. Oracle: after `pause --chnage C` and `inbox --json` no hold and no `intervention` event exist.
  Fault-injection: the table check is skipped for `pause`, and `inbox` is given `--json`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/switches_test.exs`.

## 6. Who acts

- [x] 6.1 Write `coding-loop/FR-438/S1` and `S2` first in the same file; red on `main`. Then refuse a `--by` other than `person` or `orchestrator`, record the `--by` on the `intervention` event of `pause` and `resume`, and lift a hold with the `--by` as `lifted_by` on every `resume` form. Verify S1, S2. Oracle: the hold's `by` and `lifted_by` and both events carry `orchestrator`; `pause --by robot` writes nothing.
  Fault-injection: generic `resume` lifts with `person` whatever `--by` says, and `--by robot` falls back to `person`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/switches_test.exs`.

## 7. Pause one change

- [x] 7.1 Write `coding-loop/FR-436/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/pause_change_test.exs` over two live loops in unit shims; red on `main`. Then add `pause --change NAME [--by] [--reason]`: place the `change:NAME` hold, then stop each live code loop running NAME through `Lagrange.Loop.Stop` with `release: true`, and leave every other loop alone; usage text and the orchestrator skill's tool reference name it. Verify S1 to S4. Oracle: D's unit state, loop outcome and claim are byte-equal before and after; C's branch sha is unchanged.
  Fault-injection: every live loop is stopped, and the hold is placed only after the stop succeeds.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/pause_change_test.exs`.
- [x] 7.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate stop-one-loop-and-hand-its-change-back --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
  Verify: on land/1118c at 4a271b0e3 `mix precommit` exit 0 (green, tree e1df8da60157), `mix gatehouse.openspec.ids` 0 collisions, `mix gatehouse.openspec.check` clean, `openspec validate stop-one-loop-and-hand-its-change-back --strict` valid.
