## Context

`Runner.start/7` cuts the loop branch from the loop's base (`Loop.base`, the
`--base` ref or `Gatehouse.Base.ref/1`, e.g. `origin/main` on the server).
`Watch.tick/2` fetches the base's remote before it starts a loop; the runner
never fetches or merges afterwards. `cut_from_dependency/3` is the only code
that moves a loop branch. `Land.land/5` rebases the branch on the local base
branch at the finish, so the landing already copes with a moved base; the
turns before it do not.

Callers of the two entry points: `run_task/2` is called by `run_tasks/3` (each
open task) and `fix/6` (finish repairs). `answer/4` is called only by
`mix lagrange.loop answer`, which prints the outcome and exits with its code.

## Decisions

### D1. The runner merges, before the turn, from the loop's base ref

`bring_base/3` in `Runner` runs right after the branch switch in
`run_task/2` and after the resume in `answer/4`. It fetches the base's remote
(`Git.fetch_base/2`, moved from `Watch` so both share it), and merges only
when `git merge-base --is-ancestor BASE HEAD` fails. The merge is `git merge
--no-edit BASE` under `Git.runner_env()`, the same identity as the task
commits; git's own `Merge ...` subject passes the commit-msg hook. Landing
still rebases on the base head; a clean merge commit drops out of that
rebase because its base commits are already in the base.

### D2. Merge only on a clean tree, then carry the kept diff by re-applying it

At both points the runner's own flow leaves the tree clean: a closed task is
committed, a parked or stalled task's diff is kept under its ref and the tree
reset (`Worktree.keep/2`). So the merge runs on a clean tree, and in
`answer/4` the kept diff is restored after it with `Worktree.restore/2`, as
before but on the merged head. Carrying a dirty diff through the merge
(stash or `merge --autostash`) would put the diff at risk on a conflict and
use the shared stash stack. A tree that is not clean or has `MERGE_HEAD`
(the finish's conflict repair, `Finish.conflict/2`, leaves a merge in
progress for its coder) is not merged; the turn runs as before.

### D3. A conflict resets to the pre-merge head and parks

A failed merge or a failed restore of the kept diff reads the unmerged paths
(`git diff --name-only --diff-filter=U`), then `reset --hard` to the head
before the merge and `clean -fd`. The tree was clean before, so this is the
abort and loses nothing; the kept diff stays under its ref. In `run_task/2`
the task gets a task run parked with the ask; in `answer/4` the resumed run
parks again with the ask and keeps its ref and session, and `answer/4`
returns `{:ok, :waiting}`. The ask tells the person to merge the base into
the branch resolving those paths and answer again.

A change whose base conflicted once is not merged again in the same loop
run: its later tasks run on the branch as it is, as they do today, so one
conflict parks one task, not every later task of the change.

### D4. The stop rule says the runner merges

The coder's stop rule in `RolePrompt` reads "The runner commits each task
once its check passes and merges the base into the branch before each turn;
make no commit or merge of your own". An answer's prompt carries the same
fixed fields, so an answer asking for a merge meets a coder told that the
runner already did it.

## Reuse record

- `Lagrange.Loop.Git` for every git call (`Lagrange.Storage.OneGitCallSiteTest`).
- `Watch`'s remote fetch, moved to `Git.fetch_base/2`.
- `Worktree.restore/2` for the kept diff; `TaskRun` `:park`/`:resume` actions.

## Enforcement

`coding-loop/FR-253/S1`..`S4` in
`packages/lagrange_loop/test/lagrange/loop/base_merge_test.exs`.
