## 1. The watch

- [x] 1.1 Write `coding-loop/FR-12410/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/claims_batch_test.exs` with a bare repository that counts its pushes; S1 is red on the base. Then let `Lagrange.Loop.Claims.tend/2` collect the refreshes and push them through one new function of `Lagrange.Loop.IdClaims` (or the module that holds `replace/7`). Fault-injection plan: push without a lease; S2 catches it. {tokens: 60000} {tier: deep}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex:213 -- push the batch with --force and no lease
  Caught-by: packages/lagrange_loop/test/lagrange/loop/claims_batch_test.exs:96 -- `coding-loop/FR-12410/S2`: the claim another holder took meanwhile is overwritten
- [x] 1.2 Write `coding-loop/FR-12413/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/failures_reread_test.exs`; S1 is red on the base. Then add the clause to `Lagrange.Loop.Failures`. Fault-injection plan: count any withdrawal as transient; S2 catches it. {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/failures.ex:161 -- count any withdrawal as transient
  Caught-by: packages/lagrange_loop/test/lagrange/loop/failures_reread_test.exs:103 -- `coding-loop/FR-12413/S2`: the loop's class is transient, not merits

## 2. The orchestrator's commands

- [x] 2.1 Write `coding-loop/FR-12411/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/batch_verbs_test.exs`; then let the four verbs of `mix lagrange.loop` and their MCP tools take several targets. Fault-injection plan: stop at the first refusal; S2 catches it. {tokens: 80000} {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:3372 -- stop at the first refusal
  Caught-by: packages/lagrange_loop/test/lagrange/loop/batch_verbs_test.exs:89 -- `coding-loop/FR-12411/S2`: the third item stays undecided
- [x] 2.2 Write `coding-loop/FR-12412/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/checkin_tick_test.exs`; then extend `Lagrange.Loop.Checkin` and set its sources in the host role. Fault-injection plan: read a hand-back as landed by its branch name; S1 catches it. {after: 2.1} {tokens: 90000} {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/checkin_sources.ex:75 -- read a hand-back as landed by its branch name
  Caught-by: packages/lagrange_loop/test/lagrange/loop/checkin_tick_test.exs:103 -- `coding-loop/FR-12412/S1`: the landed lane is named too
- [ ] 2.3 {no-behavior: skill text} In the orchestrator skill, "The cycle": a tick is one `checkin` and one batch call per verb. Verify the skill's evals still pass. {after: 2.2} {tokens: 8000} {tier: standard}

## 3. Gates

- [ ] 3.1 {no-behavior: a measurement} After the roll-out on the loop host, record the tick's milliseconds, the seconds of `checkin` and the calls of one tick in `docs/agents/measurements.md` as MEASURED, against 155 to 263 s, 37 s and five to eight calls. {after: 2.3} {tokens: 6000} {tier: standard}
- [ ] 3.2 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate batch-the-loops-verbs-and-its-tick --strict`; each exits 0. {after: 2.3} {tokens: 10000} {tier: standard}
