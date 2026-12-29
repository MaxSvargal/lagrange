# SCR-004: a parked run's worktree never ages out, so the 142 GB recurrence is not prevented

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: let a worktree used by a `waiting` task run whose diff is saved under `refs/loop/<run>/<task>` age out after `parked_worktree_ttl_days` (default 7), through the same attic write and removal as `coding-loop/FR-353`, keeping the branch, the ref and the task run row; keep a `stalled` run's worktree whatever its age.

## Trigger

Signature: contradiction
Criterion: coding-loop/FR-353
Iterations affected: none yet (found while implementing tasks 1.1 and 1.2)
Cost to date on this criterion: $0.00

## Current text

> A worktree in use, as `coding-loop/FR-352` defines it, SHALL be kept
> whatever its age. (`coding-loop/FR-353`)

> gc SHALL keep a worktree in use and its branch, whether it is clean,
> merged or older than `worktree_ttl_days`, and SHALL list it as `parked`
> with the run and its ask's first line. A worktree that is clean and
> merged is not, by that alone, without work: the parked diff lives under
> `refs/loop/<run>/<task>`. (`coding-loop/FR-352`)

## Why the loop cannot satisfy it

MEASURED 2026-11-16 on dev1 (orchestrator): 193 parked Lagrange runs and
39 RESHER runs kept their worktrees, 142 GB under `~/loops/_loop/worktrees`,
because gc keeps every parked run. Scenario `coding-loop/FR-353/S3` and the
text above make "in use" win over age, so the age rule of FR-353 never
applies to a parked run. Implemented as written, gc still keeps all 232
worktrees and the disk fills again the next time runs park faster than a
person answers. The design (D3) says the attic ref lets a person recover a
removed worktree, but the requirement forbids the one removal that matters
most.

A `waiting` run already saved its diff under `refs/loop/<run>/<task>`
(`ref:` in the `park` action), so the worktree is a cache of that ref and
the branch. A `stalled` run records only its ask, so its worktree is the
only copy of its uncommitted work.

## Fault layer

Spec

The gap is in the approved requirement and scenario S3, not in the
implementation of tasks 1.1 and 1.2, which follow them.

## Proposed replacement

Replace the last sentence of `coding-loop/FR-353` with:

> A worktree used by a task run in state `stalled` SHALL be kept whatever
> its age. A worktree used by a task run in state `waiting` SHALL be kept
> until it is older than `worktree_ttl_days` or, when `refs/loop/<run>/<task>`
> holds the run's saved diff, `parked_worktree_ttl_days` (default 7); gc
> then writes `refs/loop-attic/<branch>` as for any aged worktree, removes
> the worktree, and keeps the branch, the ref and the task run, and SHALL
> list the run as `parked` with the note that its worktree is removed. A
> `waiting` run without a saved ref SHALL be kept whatever its age.

Add a scenario:

> `{#coding-loop/FR-353/S4}` Given a worktree 8 days old of a loop that
> ended `failed`, with a task run in state `waiting` whose `ref` names an
> existing `refs/loop/<run>/<task>`, when gc runs, then the worktree is
> gone, its branch and that ref remain, `refs/loop-attic/<branch>` holds
> its uncommitted file, and gc lists the run as `parked`.

Amend `coding-loop/FR-352` S5: "stays" applies to a worktree younger than
the parked ttl.

Add to design D1: "A `waiting` run's saved diff is the source; its worktree
is a cache removed after `parked_worktree_ttl_days`." Add `parked_worktree_ttl_days: 7` to
the `loop:` config.

## Behavior change?

**YES**

A parked run that nobody answered for 7 days loses its worktree directory.
The branch, the saved diff and the attic ref stay. A person must decide the
age and that a `waiting` run may resume without its worktree: the resume
path must recreate the worktree from the branch, and the attic ref holds
anything uncommitted.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] design.md (D1, D3)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for coding-loop/FR-352 S5 and coding-loop/FR-353 S3, S4
- [ ] the resume path of a waiting run (does it recreate a missing worktree?)

## Alternatives considered

- Age `stalled` runs as well. Rejected: a stalled run has no saved ref, so
  the attic commit would be the only copy of its work; keep it until a
  person or the watch retries it.
- One ttl for every run. Rejected: a person reads a parked ask over days; 3
  days would remove worktrees people still expect.
- Remove the parked worktree at once when its diff is saved. Rejected: the
  agent's build cache in that worktree is what makes the resume cheap for
  the first days.
- Triage by hand (what is being done on dev1 today). It frees the disk once;
  it does not stop the recurrence.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; the approved reclaim-the-build-caches-of-long-parked-worktrees-and-hold-new-runs-at-a-disk-floor (coding-loop/FR-817 to FR-819) prevents the recurrence by reclaiming a parked worktree's _build and deps, 81% of the measured 65.8 GiB, and holding new runs at a disk floor, and it keeps the worktree under coding-loop/FR-374 as a Non-Goal; FR-353's in-use rule stays as written.
Superseded-by: change reclaim-the-build-caches-of-long-parked-worktrees-and-hold-new-runs-at-a-disk-floor
