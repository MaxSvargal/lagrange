# Design

## D1. Repair-main review base

`MainRepair.red_base/2` reads SHORT from `repair-main-SHORT-N` and resolves it in the worktree; the runner's `review_base/2` takes `fork_point(HEAD, red)` for such a change and `since/2` otherwise. The design checklist reads the same base.

## D2. Batch review

After `task_landed`, `batch_review/3` builds the reviewer prompt with `Finish.prompt/3` against M^1, the base the landing merged onto, on the context `review/3` uses (`review_ctx/3`). Blocking findings become one repair task (`Finish.repair_task/4`, id `finish-batch-ID`) run at once; its commit stays on the branch and lands with the next batch or the finish.

## D3. Tick proof

`TaskLedger` refuses a newly ticked task holding `{later:`, `{waits...:` or a note starting `Waits`. With `GATEHOUSE_TASK_GATE` naming `{"passed": [...]}` it refuses a tick whose `Caught-by:` path is not listed. The runner's front check (`:async`, `:end`) runs the ticked task's `Caught-by:` files through `FocusedTests.run/2` and writes the file to the worktree's git dir before the guards.

`TaskLedger.to_prove/2` is the one selection for both sides: the `Caught-by:` paths of the behaviour tasks ticked in the working tree and open at HEAD. A tick already committed was proven by its own front check. The runner leaves out missing paths, as one of them ends the focused run unrun, and repeats a red list file by file. `lagrange-mix` puts the result file into the bundle's work tree and names it `@/PATH`, as it does standard input.

## D4. Duplicate patches

`Steps.rebased?/2` compares the patch ids of the branch's own commits (`old..HEAD`, no merges) with those of `FIRST^..old`; any match forces `git rebase --force-rebase old`, where the copy becomes empty and is dropped. `git cherry` cannot see the copy once the branch merged main, as the copy is then on both sides.

## Forward review

### Related changes

- `coding-loop/FR-10175` (task landing): the batch review runs after its landing.
- `coding-loop/FR-2231` (main repair): the review base reads its change name.
- `verification/FR-1004` (task ledger): extended with two refusals.

### Options

Two-way door: each gate is one call or one clause and can be removed without a data change.

### Load and time budget

One reviewer session per batch; one focused test run per front check of a tick, and one more per cited file when that run is red; two `git log -p | git patch-id` per landing of a descending branch.

### Complexity

Four small functions in existing modules; no new module.

### Resource bounds

The patch-id ranges are the branch's own commits and main since the branch's first commit.

### Recursion and re-entry

A batch repair is a task run, not a review; it starts no other review until the next landing.

### Failure and degraded mode

A reviewer that fails or answers empty records `batch_reviewed` and starts nothing. An unreadable result file refuses the tick, as only the runner writes it. A rebase conflict leaves the base unchanged, as before.

### Security and tenancy

n/a: loop tooling, no tenant data.

### Public interface

`MainRepair.red_base/2`, `TaskLedger.gate_result/1`, `TaskLedger.caught_by/1`, `TaskLedger.to_prove/2`, `Steps.rebased?/2`; runner option `:focus`; env `GATEHOUSE_TASK_GATE`; events `batch_reviewed`, `batch_repair`.

### Observability

`batch_reviewed` and `batch_repair` events; task_ledger findings name the task and the file.

### Second and third step

The `:sync` task gate and `Land.Train` merge waves.
