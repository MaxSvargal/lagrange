## Context

The hooks live in `packages/gatehouse/priv/githooks`: `commit-msg`, `pre-commit` and `pre-push`, and the installer points a checkout's `core.hooksPath` at them. `git merge` runs `pre-merge-commit` before it makes a merge commit, and `post-merge` after a fast-forward.

## Evidence

The owner's report in the lane's brief of 2026-11-25: "the owner's own main failed its pre-push on ids and citations". READ 2026-11-25, read only:

- No log of it on 130: `/home/dev2/orch/trainq/events.log` has no event of a local main, and no train log of 2026-11-18 to 2026-11-25 names an id collision. The three `openspec.check` train reds are `citations`, `cited ids` and the bookkeeping steps.
- `ls packages/gatehouse/priv/githooks` (main 61469e52a): no `pre-merge-commit` and no `post-merge`.
- `/home/dev1/lanes/lagrange-base/.git/hooks` has only samples (`hold-a-lanes-push-on-the-cheap-checks-of-its-merge`, design.md, Evidence). A lane clone has the same gap; the owner's machine was not read.

So the gap is real on the code and reported once, and no measure supports a size. It is drafted because it is the one class the owner named that no other change holds; it ranks last.

## Decisions

### D1. The merge commit hook

`pre-merge-commit` runs on a merge into the base branch (`GATEHOUSE_BASE`, as `pre-commit` reads it) and the merge result is in the index. It checks the ids and the citations of the changes the merge adds, not the whole tree.

### D2. Fast-forwards

`post-merge` is not used: a fast-forward makes no commit to refuse. The pre-push still covers it.

### D3. A failed check refuses the merge

`git merge` then ends with the merge unmade and the tree merged in the index: `git merge --abort` undoes it. The output names the fix of each finding (`mix gatehouse.openspec.renumber CHANGE` for a collision, `--pin` for a citation).

## Risks / Trade-offs

- [A merge made on a machine without the hooks] -> nothing runs; the pre-push still refuses.
- [A merge commit slow on a large base] -> the 60 s cap of the hook.
