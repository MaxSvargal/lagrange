# SCR-001: a clean lane worktree pushed to a branch the base does not hold is never pruned

Status: accepted

Recommended: let `mix gatehouse.lanes.prune` also remove a worktree that is clean, whose head is on a remote branch (the base or not), that no process has as its working directory and whose lane has no live `claude -p` process; keep every other worktree with its reason. This is the requirement of the draft `reclaim-unused-tagged-images-and-worktrees-of-ended-lanes` (`testing/FR-1553`) of lane `lane/diskgap-1125`, folded here so one change owns worktree pruning; that draft's directory is retired on `lane/cleanup2-1125`.

## Trigger

Signature: gap
Criterion: testing/FR-1060
Iterations affected: none (found by a manual cleanup on the loop host on 2026-11-25)
Cost to date on this criterion: $0.00

## Current text

> `mix gatehouse.lanes.prune` SHALL list the linked worktrees of the
> repository and remove, with `git worktree remove` and never `--force`,
> each whose work the base holds and that is clean.

> The command SHALL keep, and print the reason for, a worktree that is
> the main checkout, the current directory's, locked, on a branch the
> base does not hold, at the base's own line with no work of its own, or
> unclean.

## Why the loop cannot satisfy it

MEASURED 2026-11-25 on 130.17.17.61 (lane `diskfix2-1125`, `/home/dev1/lanes/diskfix2-1125.md`): the lane worktree `rs151-1124` was clean, its head was on `origin/lane/rs151t-1125` and `origin/salvage/rs151-1124-1125`, no process had it as its working directory and no `claude -p` named it. The base did not hold its work, so the text keeps it as "on a branch the base does not hold", for ever; the bridge removed it by hand and freed about 1 GB. Fourteen other lane worktrees were each kept for a real reason (dirty, unpushed, live process), so the rule must keep those. `Gatehouse.Worktrees.plan/1` (`packages/gatehouse/lib/gatehouse/worktrees.ex:22`) judges only "the base holds the work and it is clean".

## Fault layer

Spec

## Proposed replacement

Add to `testing/FR-1060`:

> A worktree whose lane ended is also finished: it is clean, its head is
> on a branch of a remote (the base's or another), no process has it as its working
> directory and no `claude -p` process names its lane. The end of a lane
> is read from the process table, never from a report line. The command
> SHALL keep every other worktree and print the reason (`dirty`,
> `unpushed`, `in use`, `lane live`).

Add scenarios:

> `{#testing/FR-1060/S7}` Given a clean worktree whose head is on
> `origin/salvage/x`, with no process cwd and no live lane process, when
> `mix gatehouse.lanes.prune` runs, then the worktree is removed.

> `{#testing/FR-1060/S8}` Given a worktree with a live `claude -p` for its
> lane and another with an untracked file, when it runs, then both stay
> and each line names its reason.

## Behavior change?

**YES**

Today a lane pushed to a branch the base does not hold is kept until a person removes it; the replacement removes it once nothing uses it and its head is on a remote, so the only copy of its commits is the remote branch. A person must decide.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for testing/FR-1060

## Alternatives considered

- A separate prune for ended lanes (the diskgap draft's own requirement). Rejected: a second worktree prune beside `testing/FR-1060` and the daily `lagrange-seat-prune` (`testing/FR-1342`) would judge the same worktrees by two rules.
- Remove when the base holds the work only (today). Kept for landed lanes; it leaves salvaged and queued lanes for ever.

## Decision

By: orchestrator for the owner
Date: 2026-11-25
Rationale: the owner's standing order of 2026-11-25 to apply the orchestrator's picks ("Prinimay rekomendovannoe", ISO 9 of the Russian order) takes the Recommended line: prune also removes a clean worktree whose head is on a remote branch, with no process in it and no live lane process.
