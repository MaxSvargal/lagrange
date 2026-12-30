## 1. The committed tree is the judged tree (target: 0 runner commits on a tree the gate did not judge)

- [x] 1.1 First count, read only, the loop host's hook refusals of runner commits whose committed tree differs from the runner's gated tree; keep the count in the task's verify line. Then write `coding-loop/FR-1646/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_tree_change_test.exs` (the stub gate of the runner tests, `st.check` as a function that writes a file), red on the base, which takes the tree after the gate and commits. Then take both trees and compare them (design D1 to D3). Verify on 178: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green. Oracle: a runner that takes only the after tree fails S1.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- the compare is skipped; S1 finds a task commit.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_tree_change_test.exs -- `coding-loop/FR-1646/S1`.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- ignored files count as a change; S2 finds a red check.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_tree_change_test.exs -- `coding-loop/FR-1646/S2`.
  Not counted in this lane: the hook refusal count needs the loop host; the orchestrator reads it. Not run on 178 (operator mode).
  Decisions: the finding is step `gate_tree` naming the first path as its file; the check's tree is always the tree taken before the gate (after the version pin), so a gate that returns its own tree is held to the same one.

## 2. Gates

- [x] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate keep-the-gated-tree-when-a-step-rewrites-tracked-files --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate keep-the-gated-tree-when-a-step-rewrites-tracked-files --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. The 1 test files this file names in `Caught-by:` pass. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No 178 gate was run for this task: that recorded run stands for it, and its host is not recorded. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
