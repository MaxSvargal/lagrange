## Why

On the RESHER loop (gate@178, 2026-12-19) change
195-make-controls-web-native-first passed its finish gate at 04:08 on tree
79cef652. At 06:16 the lander graded the merge's tree 2fe0d72c green (two
`precommit` rows in `.git/gatehouse/verdicts.jsonl`), made the landing merge
6d251ece (parents 5850e639 and 8389cff2, the same tree), and at 06:17 the trunk
pre-push refused it: "precommit has no recorded pass on 6d251ece...". The
runner recorded `land_conflict` and `finish_parked` "the landing failed: ...".
Every task is done, `Lagrange.Loop.HarnessVerdict.sweep/1` does not requeue
such a park, and the tick shows "landing: 0 landed of 13 converged in 6 h".
See design.md, Evidence.

## What Changes

- The lander records the landing merge M of the graded tree as a `precommit`
  pass in the base checkout's ledger (`_build/precommit.passed`, the row
  `mix gatehouse.passed precommit` reads by commit or tree) before the push. A
  land grade that is the harness's (`coding-loop/FR-10177`) requeues the
  change; a red stays the change's repair.
- A landing push refused only because the pushed commit has no recorded pass
  is a harness verdict: the change is requeued with the watch's backoff and one
  `harness:` item, never `finish_parked`.
- `HarnessVerdict.sweep/1` requeues, once per change, a finish already parked
  on "the landing failed: ... has no recorded pass".
- One requirement, `coding-loop/FR-10308`.

## Impact

`packages/lagrange_loop`: `Lagrange.Loop.Land`, `Lagrange.Loop.Runner`,
`Lagrange.Loop.HarnessVerdict`. No schema change; no new event kind.
