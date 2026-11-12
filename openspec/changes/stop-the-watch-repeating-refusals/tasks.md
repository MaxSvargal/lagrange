## 1. Refusals back off

- [ ] 1.1 Write `coding-loop/FR-312/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_refusal_test.exs` over the fixture repository of `watch_unit_test.exs`, a preflight seam that refuses with "Unknown item", the `:start` seam recording each start and the `:now` clock; S1 red on `main`, where the tick at commit B starts the change again. Then add `Lagrange.Loop.Refusals` (`key/3`, `held/3`, `backoff/1`) and `Spend.shape/1` by design D1, and wire it into `ran/3` and `decide/2` by design D2. Verify S1, S2, `watch_unit_test.exs` and `watch_orphan_test.exs`. Oracle: in S1 the `:start` seam is never called and the waiting reason holds the run id, "Unknown item", `1` and the ISO time of refusal plus 900 s; in S2 starts happen at T+31 min and at 4 h 1 min only.
  Fault-injection: `held/3` keys by `loop.commit` instead of the change tree, and then `backoff/1` returns 15 minutes for every count.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_refusal_test.exs`.
- [ ] 1.2 Write `coding-loop/FR-312/S3` and `S4` first in the same file; S4 red on `main`, where `coding-loop/FR-281` holds the refused plan run past 16 minutes. Then make `unlanded/2` skip refused plan loops and filter plan rows through `Refusals.held/3` by design D2. Verify S3, S4 and `unlanded_plan_test.exs`. Oracle: in S3 the tick after the `tasks.md` commit calls `:start`, and the next refusal with another reason reads count 1; in S4 the 10-minute tick plans nothing with no "without landing" reason and the 16-minute tick plans the change.
  Fault-injection: the tree comparison is removed so only the backoff frees a change, and then `unlanded/2` keeps holding refused plan loops.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_refusal_test.exs`.
- [ ] 1.3 Write `coding-loop/FR-312/S5` first in the same file; red while no `refused:` item exists. Then add `Refusals.alert/3` and the per-tick `Inbox.close(root, "refused:", keep)` by design D3. Verify S5. Oracle: after the second refusal exactly one open `Item` with key `refused:<change>:code` and addressee `orchestrator` whose reason holds `2`; after the third the same item id holds `3`; after a passing start its `closed_at` is set.
  Fault-injection: the item is opened on the first refusal, and then each refusal opens a new item with its run id in the key.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_refusal_test.exs`.

## 2. One ask, one answer

- [ ] 2.1 Write `coding-loop/FR-313/S1` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/inbox_same_ask_test.exs` with waiting `TaskRun` rows; S1 red on `main`, where `entries/2` returns four entries. Then group asks in `Inbox.entries/2` by design D4. Verify S1, S3 and the inbox tests. Oracle: S1 returns two entries for C, one whose reason names `3 runs` and the two older short ids and whose evidence is the newest run's log; S3 returns two entries.
  Fault-injection: the group key drops the task, and then the shape keeps digits so asks that differ in a token count are not grouped.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/inbox_same_ask_test.exs`.
- [ ] 2.2 Write `coding-loop/FR-313/S2` first in the same file with the recorded agent turns of the answer tests; red on `main`, where the two other runs stay waiting. Then add `Inbox.withdraw_group/3` and call it from `Runner.answer/4` by design D4. Verify S2, S3 and the runner answer tests. Oracle: the two other runs have state not `:waiting` and the ask `withdrawn: answered through <id>`, one `skipped` event each with `withdrawn` set, and the other change's run is still `:waiting`.
  Fault-injection: `withdraw_group/3` withdraws every waiting run with the same shape regardless of change, and then it withdraws the answered run too.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/inbox_same_ask_test.exs`.

## 3. Metrics see refusals and crashes

- [ ] 3.1 Write `coding-loop/FR-314/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs`; red on `main`, where the row has no `refused` key and reads `unattended` true. Then count both kinds in `Status.health_metrics/3` and print them in the `metrics` command by design D5. Verify S1, S2 and the file's `coding-loop/FR-275` scenarios. Oracle: the day row equals `refused: 2, crashed: 1, unattended: false`, the other repository's event is not counted, the printed line holds `refused 2  crashed 1` and the JSON rows the same numbers.
  Fault-injection: the `crashed` kind is left out of the event filter, and then `unattended` ignores the two counts.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs`.

## 4. The preflight reads the start commit

- [ ] 4.1 Write `coding-loop/FR-315/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/preflight_test.exs` with the real `openspec` validation (tagged to skip when `openspec` is not on `PATH`, as `plan_test.exs` does) over a fixture repository whose checkout is detached with `git checkout --detach` on an older commit; S1 red on `main`, where the preflight runs in the checkout and refuses with "Unknown item". Then validate over `git archive <start commit> openspec` extracted into a temporary directory by design D6, the `:validate` seam taking that directory. Verify S1, S2 and the file's `coding-loop/FR-021` scenarios. Oracle: S1 returns `[]` and `git rev-parse HEAD` and `git status --porcelain` of the checkout are unchanged; S2 returns exactly one reason holding "fails openspec validate --strict" and no directory with the run's prefix is left under `System.tmp_dir!/0`.
  Fault-injection: `validate/2` is run with `cd: root` again, and then the archive is taken from `HEAD` instead of the start commit; each makes S1 refuse with "Unknown item".
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/preflight_test.exs`.

## 5. Gates

- [ ] 5.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-312` to `FR-315` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate stop-the-watch-repeating-refusals --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
