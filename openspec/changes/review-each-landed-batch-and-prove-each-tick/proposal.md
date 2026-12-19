## Why

The audit of 2026-12-19 (`review-1219/agents-quality.md`, sections 2, 5 and 8) measured four gaps in the loop's quality gates:

- 30 of 54 repair-main reviews ended with no verdict: their prompt diffed against the loop's start point (`origin/green`), hundreds of files of main, not the repair's own commits.
- 247 task commits of a product with 30-100 tasks per change landed in batches with no review: the reviewer runs only when a change finishes.
- 4 of 15 sampled ticks carried a known gap, 25 review findings named ticks without evidence, and 2 fault records were fake: nothing ties a tick to its `Caught-by:` test having run green.
- 23 of 96 loop commits on a product's main were second copies of a patch main already had: a landing merges a branch that holds a commit whose copy landed first.

## What Changes

- `coding-loop/FR-10455`: the review of a `repair-main-SHORT-N` change diffs from the red main commit to the branch (`Lagrange.Loop.MainRepair.red_base/2`, the runner's review base).
- `coding-loop/FR-10456`: each landing of converged tasks before the change's last (`coding-loop/FR-10175`) gets one review over that batch's diff; each blocking finding becomes a repair run of the change, which lands with its next batch.
- `verification/FR-10453`: `task_ledger` refuses a tick whose task holds a `{later:}` or waits note, and, in the runner's task gate, a tick whose cited `Caught-by:` file did not run green there. The runner's front check runs those files (`mix lagrange.focus`) and names the green ones in `GATEHOUSE_TASK_GATE`.
- `coding-loop/FR-10454`: the lander's rebase step (`Gatehouse.OpenSpec.Land.Steps.rebase/2`, shared by `Lagrange.Loop.Land`) drops each branch commit whose patch id main already holds, rebasing even a branch that already descends from main when it holds one.

Apps: `lagrange_loop`, `gatehouse_openspec`.

## Impact

- `lagrange_loop`: `Runner` (review base, batch review, front check), `MainRepair`, `Land`.
- `gatehouse_openspec`: `TaskLedger`, `Land.Steps`.
- Cost: one reviewer session per landed batch; one focused run of the tick's `Caught-by:` files per front check under `task_gate: :async` or `:end`.
- Not covered: the `:sync` task gate (the full gate judges the tick there without the result file), and the merge waves of `Land.Train`, which merge entries without a rebase.
