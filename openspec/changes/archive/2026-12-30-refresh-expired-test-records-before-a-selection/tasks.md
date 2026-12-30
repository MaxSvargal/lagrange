## 1. One walk of the graph (`testing/FR-12279`)

- [x] 1.1 Write `testing/FR-12279/S1` first in `packages/gatehouse/test/gatehouse/tests/marks_test.exs`, then add `Gatehouse.Tests.Marks` and take the closures and keys of `Gatehouse.Tests.Closure` and `Gatehouse.Tests.Reach` from it (design.md Decision 7). Rung: `property`. Verify the property and the closure, reach and key tests, whose keys stay. Oracle: a walk that joins a node to a closed component gives a start the marks of nodes it does not reach. {tier: standard}
  Verify: `mix test test/gatehouse/tests/marks_test.exs` and the 35 test files of the selection in packages/gatehouse, 246 passed
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/marks.ex:101 -- an edge into a closed component lowers the node, so the two components join
  Caught-by: packages/gatehouse/test/gatehouse/tests/marks_test.exs:30 -- "the marks of one walk are the nodes a walk for each start reaches"

## 2. A selection refreshes the records it widens for (`testing/FR-12278`)

- [x] 2.1 Write `testing/FR-12278/S1` to `S4` first in `packages/gatehouse/test/gatehouse/code_links/script_renewal_test.exs`, then add `Gatehouse.CodeLinks.load/3` and the prediction in `Gatehouse.Tests.Affected` (design.md Decisions 1 to 5). Rung: `escape: each case compiles a scratch project and selects in a VM of its own`. Verify the scenarios and the selection tests. Oracle: with no prediction S4 loads 50 files, with another limit S1 or S3 fails, and a load that stops at the first failure costs 49 files their record in S2. {tier: standard}
  Verify: `mix test test/gatehouse/code_links/script_renewal_test.exs` in packages/gatehouse, 5 passed
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/affected.ex:473 -- the prediction counts every test file, whatever its app left out
  Caught-by: packages/gatehouse/test/gatehouse/code_links/script_renewal_test.exs:189 -- "a change that selects every recorded test file loads none"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/affected.ex:440 -- a load from 49 files on
  Caught-by: packages/gatehouse/test/gatehouse/code_links/script_renewal_test.exs:178 -- "fewer test files than a load pays for run as they are"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/affected.ex:440 -- a load from 51 files on
  Caught-by: packages/gatehouse/test/gatehouse/code_links/script_renewal_test.exs:146 -- "a changed macro selects by function again after one load, and no test runs"
  Fault-injection: packages/gatehouse/lib/gatehouse/code_links.ex:140 -- the first file that does not load ends the load
  Caught-by: packages/gatehouse/test/gatehouse/code_links/script_renewal_test.exs:161 -- "a test file that does not load is named, and costs no other its record"
- [x] 2.2 Write `testing/FR-12278/S5` first in the same file, then make `Affected.moved/4` compare on the records the first graph had (design.md Decision 6). Rung: `escape: the case records a scratch project`. Verify S5 and the tests of the gate's drop. Oracle: without it the pass of S5 is dropped. {tier: standard}
  Verify: `mix test test/gatehouse/code_links/script_renewal_test.exs` in packages/gatehouse, 5 passed
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/affected.ex:372 -- the graph after the run holds the records the run wrote
  Caught-by: packages/gatehouse/test/gatehouse/code_links/script_renewal_test.exs:213 -- "a pass stays when its run gave the test file its record"
