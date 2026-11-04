## 1. Review

- [ ] 1.1 Add the reviewer step after the last task: a fresh session with tools that cannot write, its prompt from the change and the diff, its findings to a repair run, bounded by `review_rounds`, and on another model for `critical`; verify `coding-loop/FR-019/S1`, `S2` and `S3`; oracle: resuming the coder's session as the reviewer passes S1 with the coder grading itself, and S2 must catch a reviewer with write tools.

## 2. Finish

- [ ] 2.1 Add the finish: the radius's `finish:` commands, archive and lock in one runner commit, then land the branch: under the repository merge lock rebase, run `finish_gate`, fast-forward the base and record the head with its tree hash; update `Gatehouse.Mutation`'s moduledoc; a conflict, a failing gate or a refused archive goes to a repair run bounded by `finish_repairs`; push only with `push: true`; verify `coding-loop/FR-020/S1`, `S2` and `S3` and `coding-loop/FR-032/S1` and `S2`; oracle: taking the lock after the rebase lets FR-032/S1 fast-forward a base its gate never saw.
- [ ] 2.2 Read a recorded head as a green base before the first turn, and refuse a `critical` change whose `finish: [critical:]` names no `mix gatehouse.mutate`; verify `coding-loop/FR-021/S2`, `S3` and `S4`; oracle: checking only that `finish: [critical:]` is set lets S3 start, and grading every head lets S4 build a scratch worktree.
- [ ] 2.3 Remove the worktree and branch after the fast-forward, keep a parked run's, and add `mix lagrange.loop gc` with `--dry-run`; verify `coding-loop/FR-026/S1`, `S2` and `S3`; oracle: matching branches by the `loop/` prefix alone, without the run table, removes S3's interrupted run.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate review-and-land-a-finished-change --strict`.
