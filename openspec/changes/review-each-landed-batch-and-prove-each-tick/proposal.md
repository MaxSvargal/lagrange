## Why

The audit of 2026-12-19 (`review-1219/agents-quality.md`, sections 2, 5 and 8) measured four gaps in the loop's quality gates:

- 30 of 54 repair-main reviews ended with no verdict: their prompt diffed against the loop's start point (`origin/green`), hundreds of files of main, not the repair's own commits (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1604`, `review/3`).
- 247 task commits of a product with 30-100 tasks per change landed in batches with no review: the reviewer runs only when a change finishes.
- 4 of 15 sampled ticks carried a known gap, 25 review findings named ticks without evidence, and 2 fault records were fake: nothing ties a tick to its `Caught-by:` test having run green (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex`).
- 23 of 96 loop commits on a product's main were second copies of a patch main already had: a landing merges a branch that holds a commit whose copy landed first (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:232`, `rebase/2`).

The first tick proof then refused ticks whose cited test exists and is green (2026-12-28): the result file stayed on the loop host when `task_ledger` ran on a seat, the ledger judged ticks of earlier commits the front check had not run, and one red or missing file emptied the whole list.

## Evidence

- `/home/gate/manual/review-1219/agents-quality.md`, sections 2, 5 and 8 (lgauditquality-1219, measured over 2026-12-12..19).
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` on a6487db45f: `review/3` diffs from `since/2`, the fork point of `st.brings` (the start point, `origin/green` by `Git.start_point/3`); `land_task/3` lands non-last tasks with no review.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex` on a6487db45f: `rebase/2` returns `:ok` for any lane that descends from the base.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` on 48b56f3ecd: `caught/4` runs the files of the current task only and names none when their joint run is red.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix` on 48b56f3ecd: `GATEHOUSE_TASK_GATE` reaches a seat as a path of the loop host.

## What Changes

- `coding-loop/FR-10455`: the review of a `repair-main-SHORT-N` change diffs from the red main commit to the branch (`Lagrange.Loop.MainRepair.red_base/2`, the runner's review base).
- `coding-loop/FR-10456`: each landing of converged tasks before the change's last (`coding-loop/FR-10175`) gets one review over that batch's diff; each blocking finding becomes a repair run of the change, which lands with its next batch.
- `verification/FR-10453`: `task_ledger` refuses a tick whose task holds a `{later:}` or waits note, and, in the runner's task gate, a tick whose cited `Caught-by:` file did not run green there. The runner's front check runs those files (`mix lagrange.focus`) and names the green ones in `GATEHOUSE_TASK_GATE`. Runner and ledger take the ticks from one function, `TaskLedger.to_prove/2`; a red list runs again file by file; the loop host's `mix` carries the result file to a seat.
- `coding-loop/FR-10454`: the lander's rebase step (`Gatehouse.OpenSpec.Land.Steps.rebase/2`, shared by `Lagrange.Loop.Land`) drops each branch commit whose patch id main already holds, rebasing even a branch that already descends from main when it holds one.

Apps: `lagrange_loop`, `gatehouse_openspec`, `lagrange_host`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: the loop of every product, whose landed batches, repair-main reviews and ticks these gates judge.
  - Cost: one reviewer session per landed batch and one focused run of a tick's Caught-by files.
  - Escape hatch: `task_gate: :sync` keeps the front check out of the path; the batch review can be removed with its call in `land_task/3`.
- The orchestrator's lane landing through `Gatehouse.OpenSpec.Land.Steps`: main stops collecting second copies of loop commits.
  - Cost: a branch holding a copy is rebased, linearizing its merges.
  - Escape hatch: land the branch after dropping the copy by hand, as today.

## Impact

- `lagrange_loop`: `Runner` (review base, batch review, front check), `MainRepair`, `Land`.
- `gatehouse_openspec`: `TaskLedger`, `Land.Steps`.
- `lagrange_host`: the loop host's `mix`.
- Cost: one reviewer session per landed batch; one focused run of the tick's `Caught-by:` files per front check under `task_gate: :async` or `:end`.
- Not covered: the `:sync` task gate (the full gate judges the tick there without the result file), and the merge waves of `Land.Train`, which merge entries without a rebase.
