## 1. Draft changes are not rehearsed (`coding-loop/FR-246/S8`)

- [ ] 1.1 Write `coding-loop/FR-246/S8` first in
  `ops/test/loop_rehearsal_scope_test.exs`, red on `main`; then skip the
  changes whose `.openspec.yaml` reads `status: draft` in
  `Ops.LoopRehearsal` when naming the changes a diff touches, in `judge/2`
  and `pending/2`, leaving the `Change:` trailer names alone.
  Verify: `cd ops && mix test test/loop_rehearsal_scope_test.exs test/loop_rehearsal_own_changes_test.exs`
