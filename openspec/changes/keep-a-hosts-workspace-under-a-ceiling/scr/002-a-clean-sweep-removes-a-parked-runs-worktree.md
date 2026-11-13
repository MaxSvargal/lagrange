# SCR-002: a clean or stale sweep removes the worktree of a run that waits on an ask

Status: accepted

Recommended: keep every worktree a waiting or stalled task run names, whatever its loop's outcome, its cleanliness or its age, and never count "clean" or "merged" as proof that a parked run has no work.

## Trigger

Signature: contradiction
Criterion: coding-loop/FR-352, coding-loop/FR-353, deployment/FR-357 against coding-loop/FR-026 and coding-loop/FR-177
Iterations affected: none of this change yet (0 of 6 tasks); found by a manual sweep on the loop host on 2026-11-13
Cost to date on this criterion: $0.00

## Current text

> `mix lagrange.loop gc` SHALL remove each clean worktree on a `plan/` or
> `loop/` branch that the base branch holds and that no live run uses,
> whether or not the loop store records it, and SHALL delete that branch.
> (`coding-loop/FR-352`)

> A run SHALL count as live when its recorded systemd unit is active, or,
> when it records no unit, when its owner process exists. gc SHALL remove
> a worktree of no live run whose last change is older than `loop:
> [worktree_ttl_days:]` (default 3) (`coding-loop/FR-353`)

> A parked run SHALL keep both, so `--from` continues it. [...] and SHALL
> never touch a parked run, a live run, or a branch the loop did not make.
> (`coding-loop/FR-026`)

## Why the loop cannot satisfy it

MEASURED 2026-11-13 on the loop host (read-only, store `lagrange_loop_dev1`):
about 90 task runs in state `waiting` name a worktree that no longer
exists. A manual sweep on 2026-11-13 near 00:00 MSK removed every
worktree it judged "merged" or "clean" with no live unit or process, the
same tests `coding-loop/FR-352` and `FR-353` write down. Each later
`mix lagrange.loop answer RUN TEXT` on such a run raised a `MatchError`
(`~/loops/logs/triage/answer-{016e493a,7ad48fdd,99a391ec,fbbfcdf6}.log`).

A parked run fails both tests by design, not by accident:

- It is never live: a parked run has no unit and no process; it waits
  for `answer`, which starts a new process.
- Its worktree is clean: the runner keeps the parked diff under
  `refs/loop/<run>/<task>` and resets the worktree
  (`Lagrange.Loop.Worktree`, `worktree.ex:89-90`).
- Its branch is often merged: about 60 plan runs that parked with no
  commit have `HEAD` at the start commit (`1446912e4`), which the base
  holds.
- It is often older than 3 days: an ask may wait for a person longer.

So a gc that follows `coding-loop/FR-352` and `FR-353` literally deletes
the worktree of every parked run that `coding-loop/FR-026` says it SHALL
never touch, and that `coding-loop/FR-177` keeps for `parked_days`
(default 14). `deployment/FR-357` then runs that sweep daily on every
loop account, so the loss becomes automatic. "No live run uses" and
"parked run" cannot both hold for one worktree as written.

## Fault layer

Spec

The two new requirements define "in use" only by liveness and
cleanliness. The loop store's task runs, which are the only record that
a worktree waits on an ask, are not named. An implementation that
follows the text deletes parked worktrees.

## Proposed replacement

Add to `coding-loop/FR-352` and to `coding-loop/FR-353`, after "no live
run uses":

> A worktree is in use when a live run uses it, or when the loop store
> holds a task run in state `waiting` or `stalled` whose loop names the
> worktree or whose branch is the worktree's branch, whatever that
> loop's outcome is. gc SHALL keep a worktree in use and its branch,
> whether it is clean, merged or older than `worktree_ttl_days`, and
> SHALL list it as `parked` with the run and its ask's first line. A
> worktree that is clean and merged is not, by that alone, without work:
> the parked diff lives under `refs/loop/<run>/<task>`.

Add scenarios:

> `{#coding-loop/FR-352/S5}` Given a clean worktree on `plan/c/r1` at a
> commit the base holds, and a task run of loop r1 in state `waiting`
> whose loop ended `failed`, when gc runs, then the worktree and the
> branch remain and gc lists it as parked.

> `{#coding-loop/FR-353/S3}` Given a worktree 5 days old of no live run
> whose loop has a task run in state `stalled`, when gc runs, then the
> worktree remains and no `refs/loop-attic/` ref is written for it.

## Behavior change?

**YES**

Today's text removes parked worktrees after 3 days or at once when
clean and merged; the replacement keeps them until their run is
answered, abandoned or retired by `coding-loop/FR-177`. A person must
decide.

## Blast radius

coupled
Capabilities affected: coding-loop, deployment (the daily sweep of `deployment/FR-357` inherits the rule)

## Downstream regeneration required

- [x] contract.yaml
- [x] specs/coding-loop/spec.md
- [x] design.md (the sweep's inputs)
- [x] tasks.md (regenerate, do not hand-patch)
- [ ] tests for coding-loop/FR-352, coding-loop/FR-353

## Alternatives considered

- Keep the text and make `answer` re-create a missing worktree from the
  run's branch or kept ref. Needed anyway (the draft change
  `keep-a-parked-runs-worktree-for-its-answer` proposes it), but alone it
  turns every answer into a fresh checkout and `deps` build and loses
  the worktree's untracked state; rejected as the only fix.
- Count a parked run as live. Rejected: liveness means a unit or process
  in `coding-loop/FR-353/S1`, and the watch's orphan rule would then
  treat a parked run as an orphan.
- Bound parked worktrees by `coding-loop/FR-177`'s `parked_days` instead
  of keeping them forever. Kept: FR-177 already sheds their build after
  14 days and keeps the source, so this SCR adds no unbounded growth.

## Decision

By: person (owner, in chat)
Date: 2026-11-13
Rationale: accepted as recommended. A parked run's worktree is work in waiting; gc keeps it until its run is answered, abandoned or retired by `coding-loop/FR-177`.
