## Context

See proposal.md, Why. `Lagrange.Loop.Gc.plan/3` sorts loops with
`l.outcome in [:waiting, :stalled] or Map.has_key?(parked, l.id)` into
kept, so a loop that recorded `waiting` when it ended stays kept after its
last run was answered and converged. `plan/3` then offers `{:branch, b}`
for every branch of an ended loop or a merged `loop/` branch without
asking whether a kept worktree has it checked out. `Gc.apply/2` runs
`git worktree remove --force` and `git branch -D` and discards each
result, and `Mix.Tasks.Lagrange.Loop` prints `removed` for every planned
action.

## Goals / Non-Goals

**Goals:** gc frees loops with nothing parked, never loses commits doing
so, and its output is what happened.

**Non-Goals:** the git-listed worktrees, the age rule and unit liveness of
`keep-a-hosts-workspace-under-a-ceiling`, which edits the same module;
whichever lands second rebases onto the other.

## Decisions

### D1. Parked from the runs alone

Drop the outcome clause from the sort. `coding-loop/FR-374` already reads
parked from the task runs "whatever the loop's outcome", so this aligns
the code with the living spec rather than adding a rule. Alternative:
rewrite the loop's outcome when its last parked run leaves. Rejected: the
outcome is the history of how the loop ended, and the metrics read it.

### D2. An attic ref before a branch with work goes

With D1, more loops end, and an ended loop's own branches are deleted
today whatever they hold. A loop that ended `waiting` and whose runs
converged on answers may hold commits that never landed. Writing the head
to `refs/loop-attic/<branch>` (the namespace of `coding-loop/FR-353`)
keeps them for a person, costs a ref, and lets gc still free the worktree
and the branch. Alternative: keep every unmerged branch. Rejected: the
branch then blocks nothing but stays listed forever with no owner; the
attic is listed and aged by `gc --attic`.

### D3. Results, not plans

`apply/2` returns `[{action, :ok | {:error, line}}]`; the command prints
from that list and exits 1 when any is an error. The worktree removal
stops using `--force` and keeps an unclean worktree as
`coding-loop/FR-352` does. The branch filter drops any branch that
`git worktree list --porcelain` shows checked out in a kept worktree, and
lists it as kept.

## Enforcement

The scenarios of `coding-loop/FR-510` and `coding-loop/FR-511`, run over a
fixture repository and loop store, listed in `contract.yaml`.

## Reuse record

- `Lagrange.Loop.Gc.plan/3`, `apply/2`: edited, not replaced.
- `Lagrange.Loop.Git.run/3`: already returns `{:ok, out} | {:error, out}`;
  `apply/2` keeps what it returns.
- `refs/loop-attic/` of `coding-loop/FR-353` (design D3 there): the same
  namespace, so `gc --attic` lists both.
- `Lagrange.Loop.Worktree.keep/2`: considered for the attic write and not
  needed; a branch head is already a commit, so `update-ref` is enough.
- `mix gatehouse.lanes.prune` (`keep-lanes-from-filling-the-disk`):
  considered; it prunes lane worktrees, not loop branches.

## Risks / Trade-offs

- [A person relies on a `waiting` loop's worktree after its runs
  converged] → the branch's head is in the attic and the worktree is
  removed only when clean.
- [Exit non-zero breaks a timer that runs gc] → the daily timer of
  `deployment/FR-357` already treats non-zero as a journal report.

## Evidence

MEASURED 2026-11-16, triage of the loop host
(`~/loops/logs/parked-triage-2026-11-16.tsv` on dev1): 4 loops with
outcome `waiting` and every run converged, about 8 GB; 12 `removed
branch` lines for branches still checked out; 26 worktrees with no loop
row holding 128 commits not on the base; 8 live systemd loops reported
interrupted.
