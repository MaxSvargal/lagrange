## 1. Review

- [ ] 1.1 Add the reviewer step after the last task and the radius's `finish:` commands: a fresh session on `fallback:` with `--tools "Read,Grep,Glob"`, its prompt from the change, the `verification/FR-906` report and the diff, a JSON verdict `pass`, `block` or `unknown` validated against a schema, blocking findings to a repair run, bounded by `review_rounds`, one retry on `unknown`; refuse one model for `coder:` and `fallback:`; verify `coding-loop/FR-019/S1` to `S4`; oracle: resuming the coder's session as the reviewer passes S1 with the coder grading itself, S2 must catch a reviewer with write tools, and S4 must catch an `unknown` read as `pass`.
- [ ] 1.2 Show the reviewer's blocking findings and the share acted on in `status`, with the "reviewer rarely acted on" rule; verify `coding-loop/FR-019/S5`; oracle: counting every later commit as acted on passes S5 with a share over 10%.

## 2. Finish

- [ ] 2.1 Add the finish: the radius's `finish:` commands before the reviewer, archive and lock in one runner commit, then land the branch: rebase on OLD, run `finish_gate`, swap the base with `git update-ref refs/heads/BASE NEW OLD` or `git merge --ff-only NEW` in a checkout that has the base, rebase and grade again on a lost swap, and record the head with `Gates.tree_hash/1` as a run event; update `Gatehouse.Mutation`'s moduledoc; a conflict, a failing gate or a refused archive goes to a repair run bounded by `finish_repairs`; push only with `push: true`; verify `coding-loop/FR-020/S1`, `S2` and `S3` and `coding-loop/FR-032/S1`, `S2` and `S3`; oracle: `update-ref` without the old value lets FR-032/S1 move a base its gate never saw, and `update-ref` under a checked-out base fails S3's clean `git status`.
- [ ] 2.2 Read a recorded head as a green base before the first turn, and refuse a `critical` change whose `finish: [critical:]` names no `mix gatehouse.mutate`; verify `coding-loop/FR-021/S2`, `S3` and `S4`; oracle: checking only that `finish: [critical:]` is set lets S3 start, and grading every head lets S4 build a scratch worktree.
- [ ] 2.3 Remove the worktree and branch after the landing, keep a parked run's, and add `mix lagrange.loop gc` with `--dry-run`; verify `coding-loop/FR-026/S1`, `S2` and `S3`; oracle: matching branches by the `loop/` prefix alone, without the run table, removes S3's interrupted run.

## 3. Change requests

- [ ] 3.1 Decide a change request before its ask reaches a person: the deterministic checks, then a reviewer on the model that did not write it, `accept` applied as one runner commit with `Reviewed-by:` and the waiting session resumed, `reject` and `revise` back to a fresh coder session, the exceptions to a person with the reason, and the mutation finish for a change with an accepted request; verify `coding-loop/FR-035/S1` to `S5`; oracle: running the reviewer before the checks fails S2, and a reviewer always on `fallback:` fails S5.
- [ ] 3.2 Add the breakers, `resume --scr`, `scr list` and `scr revert ID --note`, and the counts in `status`; verify `coding-loop/FR-036/S1`, `S2` and `S3`; oracle: counting reverts over all accepted requests instead of the last 10 leaves S2's breaker open.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate review-and-land-a-finished-change --strict`.
