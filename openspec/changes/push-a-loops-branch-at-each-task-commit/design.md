## Context

`Runner.commit_or_park/5` is the one place a task, a repair and a stable
part are committed (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3621`, `:4672`, `:5270`). Each returns
`{:ok, sha, dropped}` on success. The run's branch is
`Worktree.branch(change, run)`. `push/2` pushes the base at a landing,
guarded by `st.config[:push] == true and Land.mirror(st.root) == :ok`.

Reuse record: that guard, `Git.run/3` with `Git.runner_env/0`, `record/5`
for events. New: one function and two event kinds.

## Decisions

### D1 Where the push sits

After `commit_or_park/5` returns `{:ok, sha, _}`, at its three callers, the
runner calls `push_branch(st, run, change, sha)`. It runs from the
worktree:

`git push origin HEAD:refs/heads/loop/<change>/<run> --force-with-lease=loop/<change>/<run>:<last>`

where `<last>` is the sha this run pushed last (empty for the first push).
The lease refuses a ref another run moved; the run owns its branch name,
so that refusal is a fault worth seeing, recorded, not retried as a force.

### D2 A failed push

A non-zero push records `branch_push_failed` with the sha and the last 20
lines of output and keeps `<last>` as it was, so the next commit pushes
both. The run goes on. `mix lagrange.loop status` names a run whose head
is ahead of its pushed sha.

### D3 Not a bare refs namespace

Kept refs (`refs/loop/<run8>/<task>`) stay local. A branch under
`refs/heads/loop/` is what a person, another seat and `git fetch` see
without special refspecs, and what the hand-back reads.

### D4 Cleanup

The branch is deleted on the mirror when the run lands or is abandoned
through the existing end paths; a sweep of stale `loop/*` branches is out
of scope.

## Enforcement

`coding-loop/FR-1988/S1` to `S3` in the loop's suite.

## Risks

- One push per task commit to a local bare mirror costs well under a
  second; a slow mirror slows each commit by that push, so the push runs
  with the runner's git timeout.

## Open questions

None.
