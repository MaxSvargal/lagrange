## Context

Risk text R2 of lane lghookgate-1128 (`~/lanes/lghookgate-1128.md`, "Risks, as draft texts"). FR-1601 is on lane/lghookgate-1128 at 38145586b; this change builds on it once it is on main.

## Decisions

- D1: the "before" tree is the one FR-1601 already takes for the reuse lookup (`Worktree.snapshot_tree/1` after the tick); the "after" tree is the same call after the gate, replacing the lazy `:tree` fill of `run_check/2`, so the check's `:tree` is always the judged tree.
- D2: the paths come from `git diff --name-only BEFORE AFTER`; the list is cut at 10 with `and N more`.
- D3: a check that is red already stays red with the finding added, so the coder sees both.

## Evidence

- Code read on origin/main: `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/runner.ex:1786` (gate call) and `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/runner.ex:1787` (tree taken after the gate), `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/worktree.ex:265` (`git add -A` of the task commit), `lagrange@e54eca443:packages/gatehouse/priv/githooks/pre-commit:142` (the hook's own gate).
- Code read on lane/lghookgate-1128: `lagrange@38145586b:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2082` (FR-1601, the ticked tree is gated).
- Not measured: how often a step rewrites a tracked file during a runner gate. Task 1.1 counts hook refusals whose committed tree differs from the runner's gated tree (both trees are recorded by `coding-loop/FR-827` where built) first.
