## Context

See proposal.md, Why. The runner parks a task through `park_kept/6`
(`runner.ex:1696`), which records a `waiting` verdict and the ask. Holds of
a run live in `st.held` (`runner.ex:330-358`) and die with the run. The
inbox groups waiting runs by change, task and `Spend.shape(ask)`
(`inbox.ex:274`, `coding-loop/FR-313`) and withdraws the group's other runs
when one is answered. `base_conflict/3` (`runner.ex:733-745`) already lists
the conflicted paths and records them in a `base_conflict` event.
`.gitattributes` declares `merge=bookkeeping` (`verification/FR-050`) and
`merge=union` (`testing/FR-942`) drivers.

## Goals / Non-Goals

**Goals:** no session is spent asking a question already open; asks are
seen when raised; conflicts a tool can resolve do not wait on anyone.

**Non-Goals:** judging overflow asks; resolving code conflicts.

## Decisions

- **D1. The hold reads the store, not the run.** Before `run_task`, the
  runner reads `TaskRun` for a `:waiting` run of the same change and task
  (the query `Inbox.waiting/1` already uses). A hit holds the change for
  this run with the reason "waits on RUN". *Alternative:* persist
  `st.held`. Rejected: the waiting run is already the truth; a second copy
  can go stale.
- **D2. Folding counts, it does not delete.** The open item keyed by
  change, task and shape gets `raised` and `last_raised` in its data
  (`Inbox.revise/3` already rewrites an open item). Runs from before D1
  that are still waiting stay listed under the item, so `withdraw_group/3`
  still ends them on the answer.
- **D3. A rule answers only what a tool already resolves.** A path
  qualifies when `git check-attr merge PATH` names a driver, when it is in
  the generated-file list with its writer (`testing/FR-1027`, draft
  `see-the-unlanded-lanes`), or when it is a lock file (`mix.lock`,
  `package-lock.json`) that the branch did not change since the fork.
  Anything else disqualifies the whole ask. The merge runs in a throwaway
  detached worktree (`git worktree add --detach`), so a failed attempt
  leaves the branch untouched.
- **D4. The answer is the merge, gated.** A green commit gate on the merged
  tree is required before `answer`; the answer text names the merge commit
  and the rule, so the resumed session starts from the merged branch.
- **D5. Every rule answer is audited** in the decision log and as a stream
  row, with `Answered-By: rule:NAME`, so the steward's metrics count it as
  closed without a person or orchestrator.

## Edge cases

- **Concurrent asks:** two runs of one change parking in the same second
  produce one item (keyed) with `raised: 2`.
- **Host reboot mid-merge:** the throwaway worktree is pruned by
  `git worktree prune` at the next attempt; the ask is still open and is
  retried once.
- **Stale base:** the merge uses the mirror's base ref after a fetch, never
  a local branch (draft `judge-every-verdict-against-the-mirror`).
- **Wrong rule:** a driver that produces a broken file fails the gate
  (FR-364/S4) and the ask stays.
- **Lost notification:** the `ask` row persists; the idle alarm repeats
  hourly (`coding-loop/FR-356`).

## Reuse record

- `Lagrange.Loop.Inbox` grouping, `revise/3` and `withdraw_group/3`
  (`coding-loop/FR-313`): reused for folding.
- `Runner.base_conflict/3` paths and event: the rule input.
- The `bookkeeping` and `union` merge drivers (`verification/FR-050`,
  `testing/FR-942`).
- `Lagrange.Loop.Worktree` for the throwaway worktree.
- `Runner.answer` (`coding-loop/FR-005`) for the answer; no new resume path.

## Risks / Trade-offs

- [A held change never resumes because its ask is never answered] -> the
  ask is a stream row and the idle alarm repeats it; the steward or person
  answers.
- [A union merge duplicates a heading] -> the gate checks the files it
  owns; a check that misses it is a gap in that check, raised as a finding.
