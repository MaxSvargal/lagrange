## 1. The step

- [x] 1.1 Write `coding-loop/FR-246/S5` and `S6` first in `ops/test/loop_rehearsal_scope_test.exs`, over a fixture repository with three open changes and a stale `rehearsal.txt` for two; red while `Ops.LoopRehearsal.verdict/2` names every change a `Change:` trailer or path of the branch lists. Then make the `precommit` run judge only the changes the diff touches or a `Change:` trailer of the commit names, and `prepush` the whole set. Verify with `cd ops && mix test test/loop_rehearsal_scope_test.exs`. Fault-injection plan: judge all open changes at `precommit`; S5 fails because it names `x` and `y`. Oracle: a step that judges nothing at `precommit` passes S5 and fails S6, which needs the whole set at `prepush`. {tokens: 25000}
  Fault-injection: ops/lib/loop_rehearsal.ex -- `:touched` scope replaced by every open change at precommit
  Caught-by: ops/test/loop_rehearsal_scope_test.exs -- coding-loop/FR-246/S5 names x and y

- [x] 1.2 A name the branch carries whose change directory the diff deleted, with no archived copy, is not an open change: the `prepush` verdict skips it as `pending/2` does, so the step can pass; a deleted change with an archived copy is still judged. Verify with `cd ops && mix test test/loop_rehearsal_scope_test.exs`.
  Fault-injection: ops/lib/loop_rehearsal.ex -- the `gone?/2` skip removed from `verdict/2`
  Caught-by: ops/test/loop_rehearsal_scope_test.exs -- "prepush skips a change the diff deleted with no archived copy" fails naming `rehearse gone`

## 2. Land

- [x] 2.1 Write `coding-loop/FR-246/S7` first in `ops/test/land_test.exs`; red while `mix lagrange.land` fails on a stale rehearsal. Then make the land run rehearse each stale change as the orchestrator actor on the land tree and commit the `rehearsal.txt` files there before its gates. Verify with `cd ops && mix test test/land_test.exs`. Fault-injection plan: commit nothing after the rehearsal; S7 fails because the tree is dirty at the gates. Oracle: a land that rehearses but runs as the agent actor passes the file check and fails S7's actor assertion. {tokens: 30000}
  Fault-injection: ops/lib/land.ex -- the rehearsal commit step removed, rehearsal.txt left uncommitted
  Caught-by: ops/test/land_test.exs -- coding-loop/FR-246/S7 finds the tree dirty and no Rehearse commits
