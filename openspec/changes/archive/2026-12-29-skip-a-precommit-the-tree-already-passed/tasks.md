## 1. Record and honour the pass

- [x] 1.1 Write `testing/FR-1113/S4` first, then record a `precommit` verdict from `Gatehouse.Gates` after a green run whose tree is unchanged; verify S4 and that a green run records a row; oracle: recording before `report/2` raises passes nothing and writes a row for a failed run.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `record_tree_pass` moved before `report` so a failed run records
  Caught-by: packages/gatehouse/test/gatehouse/gates_tree_pass_test.exs -- "testing/FR-1113/S4 a failed precommit records nothing"
- [x] 1.2 Write `testing/FR-1113/S1` to `S3` first, then share one skip rule (`verdict_stands` in `gate-lib.sh`) between `background-gate.sh` and `gate-worker.sh`; verify S1 to S3; oracle: dropping the `git diff --quiet` test fails S3.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-lib.sh -- the `git diff --quiet` line removed
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs -- "testing/FR-1113/S3 an unstaged edit to a tracked file makes the commit run the gate"

## 2. Return early

- [x] 2.1 Write `testing/FR-1113/S5` first, then return from `Gatehouse.Gates` before any step when the record holds a green `precommit` on the working-tree hash and neither `--all` nor `--base` is given; document it in `docs/agents/gates.md`; verify S5; oracle: ignoring `all:` makes the `--all` assertion pass nothing new, ignoring the verdict status skips on a red verdict.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- the `"status" => "ok"` match widened to any verdict
  Caught-by: packages/gatehouse/test/gatehouse/gates_tree_pass_test.exs -- "testing/FR-1113/S5 a red verdict on the tree runs the steps"

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate skip-a-precommit-the-tree-already-passed --strict`.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
