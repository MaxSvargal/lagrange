## 1. The refused-commit rule (`coding-loop/FR-1627`)

- [x] 1.1 Write `coding-loop/FR-1627/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/refused_commit_rule_test.exs` over a temporary repository with a refusing hook and a moved base; S1 is red on the base (the run parks). Then add the merge-and-retry in the refused-commit path of the runner, the `base_merged_commit` rule answer and the `loop: [refused_commit_rule:]` key. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/refused_commit_rule_test.exs` green (run on the check host).
  Fault-injection: retry without merging the base (caught by S1); retry more than once (caught by S2, the hook counts its calls); merge when the base has not moved (caught by S3).
  Caught-by: `coding-loop/FR-1627/S1`, `S2`, `S3`.
  Decision: the rule sits in `commit_or_park/5` of the runner, after the index-lock and nothing-staged retries; it skips a refusal whose cause is the machine and a stable-part commit whose tree another ref holds. The diff is kept under `refs/loop/RUN/TASK-merge` while the base merges; a base that is an ancestor of the branch fast-forwards, so S1 asserts the base is in the branch rather than a merge commit. A conflict or a second refusal parks without resuming the coder, the ask naming the conflicting paths or both refusals.
  Ran once locally (the write hook runs it): 3 passed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `merge_and_commit/5` commits again without the merge
  Caught-by: packages/lagrange_loop/test/lagrange/loop/refused_commit_rule_test.exs -- "a refusal the moved base fixes is merged and committed again"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- a second refusal is retried again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/refused_commit_rule_test.exs -- "a second refusal parks the run naming both refusals" (the hook counts 2 calls)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `base_moved/2` reports a move when the base is in the branch
  Caught-by: packages/lagrange_loop/test/lagrange/loop/refused_commit_rule_test.exs -- "a refusal on an unmoved base parks as before" (one hook call)

## 2. Answer by loop id (`coding-loop/FR-1628`)

- [x] 2.1 Write `coding-loop/FR-1628/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/answer_by_loop_test.exs` over the test store; S1 is red on the base ("no run"). Then add the fallback lookup to `Lagrange.Loop.Decide`. {tokens: 30000}
  Verify: `mix test test/lagrange/loop/answer_by_loop_test.exs` green (check host).
  Fault-injection: answer the newest of several runs (caught by S2); look up a loop id before a run id (caught by a run whose id prefix equals a loop's, in S1's fixture).
  Caught-by: `coding-loop/FR-1628/S1`, `S2`.
  Decision: the lookup is `Decide.run_for/2`, used by `decide/4` for a `{:run, id}` target and by the `answer` command, which prints the short id of the run it used. A uuid-shaped id that names no run is tried as a loop id prefix first, then any id as a change name, over the waiting runs of the repository only.
  Not run in this lane (operator mode: no tests, compile over 2 minutes); the orchestrator's end gate runs the Verify line.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex -- `run_for/2` tries the loop id before `find_run/2`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/answer_by_loop_test.exs:58 -- "a loop id with one waiting run is answered" (the decoy run whose id shares the shadow loop's prefix)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex -- `waiting_for/2` takes the newest of several runs
  Caught-by: packages/lagrange_loop/test/lagrange/loop/answer_by_loop_test.exs:82 -- "several waiting runs are listed, not guessed"

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate answer-hook-refused-commits-by-rule-and-asks-by-loop-id --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
