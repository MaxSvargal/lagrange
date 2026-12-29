## 1. Count once and continue once

- [x] 1.1 Write `coding-loop/FR-376/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/session_spend_test.exs` with a fake agent that emits three `assistant` events per message id; S1 is red, the turn halts at its first call. Then count each message id once by design D1 and name the halt kind by D2. Verify S1, S2 and the existing `coding-loop/FR-285/S1`. Oracle: a counter that adds only the first event of each call passes S1; one that counts every event halts S2. {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the turn's `on_call` added every event's context, not only a new message id's, so a call of three events counted three times
  Caught-by: packages/lagrange_loop/test/lagrange/loop/session_spend_test.exs:30 -- "a call of several events counts once" (and :58 "a turn under the cap is not halted")
- [x] 1.2 Write `coding-loop/FR-377/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/overflow_continue_test.exs`; S1 is red with outcome `choose`. Then choose `continue` for a note-less `hard` halt by design D3. Verify S1, S2 and the existing overflow tests unedited. Oracle: a rule that continues every note-less halt fails S2's "no third turn"; one that continues a `total` halt fails `coding-loop/FR-376/S1`. {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `overflowed/7` continued every note-less `hard` halt, without the "not continued yet" test, so a second halt ran a third turn
  Caught-by: packages/lagrange_loop/test/lagrange/loop/overflow_continue_test.exs:45 -- "the second note-less halt of the task parks choose"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the continue clause took kind `total` and `over_total/2` was dropped from `blocked`, so a cap halt continued
  Caught-by: packages/lagrange_loop/test/lagrange/loop/session_spend_test.exs:30 -- "a call of several events counts once"
  Note: `coding-loop/FR-053/S5` in `soft_limit_test.exs` matched `{:ok, :waiting, _}` and read the kept work from the parked run, beyond its scenario text; with FR-377 the note-less halt continues, so the test now accepts any loop outcome and reads the kept work from the overflow event's ref (trailer `Test-Rewrite:`).

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate count-each-call-once-against-the-session-spend --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
  Verify: `mix gatehouse.openspec.ids` exit 0 (id collisions: 0); `mix gatehouse.openspec.check` exit 0 (openspec: clean, advisories outside this change); `openspec validate count-each-call-once-against-the-session-spend --strict` exit 0; `mix precommit` runs on the commit's tree through `task_commit`.
