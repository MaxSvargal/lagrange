## 1. The refused-commit rule (`coding-loop/FR-1627`)

- [ ] 1.1 Write `coding-loop/FR-1627/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/refused_commit_rule_test.exs` over a temporary repository with a refusing hook and a moved base; S1 is red on the base (the run parks). Then add the merge-and-retry in the refused-commit path of the runner, the `base_merged_commit` rule answer and the `loop: [refused_commit_rule:]` key. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/refused_commit_rule_test.exs` green (run on the check host).
  Fault-injection: retry without merging the base (caught by S1); retry more than once (caught by S2, the hook counts its calls); merge when the base has not moved (caught by S3).
  Caught-by: `coding-loop/FR-1627/S1`, `S2`, `S3`.

## 2. Answer by loop id (`coding-loop/FR-1628`)

- [ ] 2.1 Write `coding-loop/FR-1628/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/answer_by_loop_test.exs` over the test store; S1 is red on the base ("no run"). Then add the fallback lookup to `Lagrange.Loop.Decide`. {tokens: 30000}
  Verify: `mix test test/lagrange/loop/answer_by_loop_test.exs` green (check host).
  Fault-injection: answer the newest of several runs (caught by S2); look up a loop id before a run id (caught by a run whose id prefix equals a loop's, in S1's fixture).
  Caught-by: `coding-loop/FR-1628/S1`, `S2`.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate answer-hook-refused-commits-by-rule-and-asks-by-loop-id --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
