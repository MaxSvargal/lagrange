## 1. The committed tree is the judged tree (target: 0 runner commits on a tree the gate did not judge)

- [x] 1.1 First count, read only, the loop host's hook refusals of runner commits whose committed tree differs from the runner's gated tree; keep the count in the task's verify line. Then write `coding-loop/FR-1646/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_tree_change_test.exs` (the stub gate of the runner tests, `st.check` as a function that writes a file), red on the base, which takes the tree after the gate and commits. Then take both trees and compare them (design D1 to D3). Verify on 178: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green. Oracle: a runner that takes only the after tree fails S1.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- the compare is skipped; S1 finds a task commit.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_tree_change_test.exs` (`coding-loop/FR-1646/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- ignored files count as a change; S2 finds a red check.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_tree_change_test.exs` (`coding-loop/FR-1646/S2`).
  Not counted in this lane: the hook refusal count needs the loop host; the orchestrator reads it. Not run on 178 (operator mode).
  Decisions: the finding is step `gate_tree` naming the first path as its file; the check's tree is always the tree taken before the gate (after the version pin), so a gate that returns its own tree is held to the same one.

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate keep-the-gated-tree-when-a-step-rewrites-tracked-files --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
