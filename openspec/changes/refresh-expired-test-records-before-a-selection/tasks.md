## 1. One walk of the graph (`testing/FR-12279`)

- [ ] 1.1 Write `testing/FR-12279/S1` first in `packages/gatehouse/test/gatehouse/tests/marks_test.exs`, then add `Gatehouse.Tests.Marks` and take the closures and keys of `Gatehouse.Tests.Closure` and `Gatehouse.Tests.Reach` from it (design.md Decision 7). Rung: `property`. Verify the property and the closure, reach and key tests, whose keys stay. Oracle: a walk that joins a node to a closed component gives a start the marks of nodes it does not reach. {tier: standard}

## 2. A selection refreshes the records it widens for (`testing/FR-12278`)

- [ ] 2.1 Write `testing/FR-12278/S1` to `S4` first in `packages/gatehouse/test/gatehouse/code_links/script_renewal_test.exs`, then add `Gatehouse.CodeLinks.load/3` and the prediction in `Gatehouse.Tests.Affected` (design.md Decisions 1 to 5). Rung: `escape: each case compiles a scratch project and selects in a VM of its own`. Verify the scenarios and the selection tests. Oracle: with no prediction S4 loads 50 files, with another limit S1 or S3 fails, and a load that stops at the first failure costs 49 files their record in S2. {tier: standard}
- [ ] 2.2 Write `testing/FR-12278/S5` first in the same file, then make `Affected.moved/4` compare on the records the first graph had (design.md Decision 6). Rung: `escape: the case records a scratch project`. Verify S5 and the tests of the gate's drop. Oracle: without it the pass of S5 is dropped. {tier: standard}
