## Context

See proposal.md - Why. Code as of `ada9cea07`:

- `Lagrange.Loop.Gc.sort/1` (`gc.ex:46-55`) classifies a loop by
  `loop.outcome` alone: `:waiting` and `:stalled` are parked, a nil
  outcome is live or interrupted, and every other outcome is ended.
  `plan/2` then lists an ended loop's worktree (`gc.ex:27`) and its own
  branches (`gc.ex:32`), and `apply/2` removes them with `git worktree
  remove --force` and `git branch -D` (`gc.ex:41-42`).
- The watch's orphan rule (`watch.ex:827-847`) records `orphaned` and
  sets the loop's outcome to `:failed` (`watch.ex:845`). It leaves the
  loop's task runs as they were, so a run parked on an ask stays
  `waiting` under a loop gc reads as ended.
- A parked run's worktree is clean on purpose: the runner keeps the
  task's diff under `refs/loop/<run8>/<task>` and resets the worktree
  (`worktree.ex:89-90`).
- `Runner.answer/4` matches `:ok = Worktree.switch(worktree, run.branch)`
  inside its `with` (`runner.ex:1958`). With the directory gone, `git -C`
  answers `{:error, {128, "fatal: cannot change to '<wt>' ..."}}` and the
  match raises. The same pattern is at `runner.ex:836`.
- `answer/4` resumes the run (`runner.ex:2003`, `waiting` to `running`)
  and withdraws its Inbox item (`runner.ex:2004`) before it brings the
  base (`runner.ex:2006`). `bring_base/3` restores the kept diff with
  `:ok = restore_kept(wt, kept)` when the tree is dirty or the base is
  already in the branch (`runner.ex:707`, `runner.ex:710`), so a failed
  restore raises with the run `running`. A raise or a kill anywhere in
  the turn that follows does the same. Nothing returns such a run to
  `waiting`: the watch reads loops, not task runs (`watch.ex:581-586`,
  `watch.ex:316-336`), and `answer` refuses a run that is not `waiting`
  (`runner.ex:2075-2076`).
- On a merge conflict or a kept-diff conflict, `bring_base/3` calls
  `base_conflict/3` (`runner.ex:726`, `runner.ex:734-746`), which resets
  the tree and returns an ask; `answer/4` parks the run on it
  (`runner.ex:2009-2018`) before `deliver/6` runs, so the answer the
  person just gave never reaches a coder. The existing test pins this:
  the second `coding-loop/FR-253/S3` test of `base_merge_test.exs`.

## Measurements

MEASURED 2026-11-13 on the loop host, read-only:

- About 90 task runs in state `waiting` name a worktree that does not
  exist. Most are plan runs at `1446912e4` with their branch present;
  the code runs of loops that ended `failed` (for example `758ba286`,
  OOM-killed 2026-11-12 18:39) have lost their branch too.
- Kept refs survive: `refs/loop/016e493a/3.1`, `refs/loop/7ad48fdd/plan`,
  `refs/loop/99a391ec/4.2`, `refs/loop/fbbfcdf6/5.1`.
- `~/loops/logs/triage/answer-{016e493a,7ad48fdd,99a391ec,fbbfcdf6}.log`
  each end in a `MatchError` at `runner.ex:1958`.
- 27 task runs are in state `running` under a loop that has an
  outcome, 16 of them with an ask (for example `31629eac`, `a64f4a4a`,
  `0c0e9a4a`, `3bc45f5e`; `05051eae` under a `stalled` loop).
- Of the answer logs under `/home/dev1/orch-answers/`, 17 end in a
  `MatchError` at `runner.ex:1958` (missing worktree, run still
  `waiting`), `31629eac` at `runner.ex:707` (a regenerated
  `packages/gatehouse/api.snapshot` blocked the kept diff's
  cherry-pick) and `a64f4a4a` at `runner.ex:710` (the kept diff
  conflicts with its own branch). Both of the last two are left
  `running`; the other ghosts have no stack trace, so their process
  ended mid-turn.
- The removals came from a manual sweep near 00:00 MSK: `mix
  lagrange.loop gc` in both repositories (24 worktrees and 45 branches
  in lagrange, one in RESHER) and a hand `git worktree remove` of
  worktrees judged merged or clean with no live unit.

## Goals / Non-Goals

Goals: gc never removes what a waiting run needs; an answer never
raises; a run is `running` only while a process runs it; the coder that
receives the answer also receives the conflict. Non-goals are in the proposal.

## Decisions

### D1. Parked is read from the task runs, not the loop's outcome

gc reads the task runs of the loops it plans over and counts a loop as
parked when any is `waiting` or `stalled`. Alternative: have the orphan
rule set the loop's outcome to `:waiting` when it has a waiting run.
Rejected: `resume-a-loop-a-watch-restart-orphaned` keys its restart on
loops that ended `orphaned` and failed, and a person reads `failed` as
the truth about the runner. The task runs are the record an answer
uses, so gc reads the same record.

### D2. The answer re-adds the worktree before it switches

Before the switch, `answer` checks the recorded directory. Missing, it
runs `git worktree prune` and then `git worktree add <path> <branch>`;
with the branch gone, `git worktree add -b <branch> <path> <ref>^`,
the head the run parked on, so `bring_base/3` puts the kept diff back
as for any answer; with both gone, `git worktree add -b <branch> <path>
<base>`, and the answer prompt gains one line saying the run's earlier
work is gone and the task starts from the base. It prepares the
worktree as the runner's start does (`prepare: true`). Alternative: a new path under the profile's
worktrees directory. Rejected: the loop row and other parked runs of
the same loop name the recorded path.

### D3. Every git step of the answer returns, none matches

The `:ok =` matches at `runner.ex:836` and `runner.ex:1958` become
`with` clauses whose error carries the step name, so `answer` returns
`{:error, text}` and the Mix task prints it and exits 1
(`coding-loop/FR-250` already defines `{:error, text}` for a harness
fault on the first turn).

### D4. A running run is live only while its process is

`answer` records `"pid"` (the BEAM's `System.pid/0`), the process's
start time from `ps -o lstart=`, and `"host"` in its `answered` event.
A `running` task run is live when its loop has no outcome (the loop's
owner runs it; the orphan rule already handles an owner that is gone),
or when its newest `answered` event names a pid on this host that
exists with the same start time. The watch runs a `reap/1` step next to
`orphans/3` on every tick, the first tick included: each `running` run
that is not live is parked with its own ask, ref and session
(`TaskRun.park`, the values it had), or faulted to `failed` when it has
no ask, with a `reaped` event naming the reason. Alternative: a new
`answering` state. Rejected: it adds a state to the machine and to
every reader, and the pid check covers the case.

### D5. After the resume, `answer` re-parks on any error

The steps from the resume to the turn's start sit in one `with` whose
`else` parks the run with the ask and ref it had and returns
`{:error, "answer: <step>: <reason>"}`; `restore_kept/2` returns
instead of matching. A raise in the turn itself is left to D4, so a
second safety net does not hide a bug. The dirty-tree case of
`31629eac` stays an error, not a reset: the uncommitted change may be
a person's.

### D6. The answer's coder takes the conflict

On an answer, `bring_base/3` returns `{:conflict_in_turn, paths, kind}`
in place of calling `base_conflict/3`. For a merge conflict it leaves
the merge in progress and does not restore the kept diff; the answer
prompt names the paths and says to resolve them, `git commit
--no-edit`, and then run `git cherry-pick --no-commit <ref> && git
reset -q`. For a kept-diff conflict it runs `git cherry-pick --quit`
and `git reset -q`, which leaves the markers in the tree and nothing
staged. After the turn the runner checks: no `MERGE_HEAD`, the base an
ancestor of HEAD, and no marker line in a named path; any miss resets
to the head before the merge and parks with the `coding-loop/FR-253`
ask, the kept ref untouched. A task's start keeps parking before any
turn: no answer waits to be delivered there. Alternative: the runner
applies the kept diff after the coder commits the merge. Rejected: the
coder's turn would end before the kept diff is back, and a second
session would be needed for one answer.

### Reuse record

- `Lagrange.Loop.Worktree.create/5`: adds a worktree with `-b` from a
  start point and prepares it. Adopted for the ref case; the branch case
  needs `git worktree add` without `-b`, a small sibling.
- `Lagrange.Loop.Worktree.restore/2`: applies a kept ref onto a
  worktree. Adopted after the add, so the parked diff is back in the
  tree as it was when the run parked.
- `Lagrange.Loop.Gc.sort/1`: kept; gains the task-run read.
- `Lagrange.Loop.Store.TaskRun` actions `park` and `fault`: adopted for
  the reaper; no new action or state.
- `Watch.orphans/3`: kept; the reaper runs next to it and shares its
  owner check for loops with no outcome.
- `Runner.base_conflict/3`: kept for a task's start and for the end of
  an answer's turn that left the conflict.
- `Gatehouse.Worktrees` (`gatehouse.lanes.prune`): judges lanes by
  merged state; not adopted, it has no store and serves lanes, not runs.

### Enforcement

The scenarios of `coding-loop/FR-374`, `FR-375`, `FR-381` and `FR-382`
in the contract, run by `mix precommit`, and the narrowed
`coding-loop/FR-253/S3`.

## Risks / Trade-offs

- [A loop whose waiting run is never answered keeps its worktree] →
  `coding-loop/FR-177` sheds its build after `parked_days` and keeps
  the source; a person can still drop the run.
- [Re-adding from the kept ref drops commits that were only on the lost
  branch] → the kept ref is the parked state the answer resumes; no
  commit after it existed.
- [A pid reused by another process keeps a ghost `running`] → the
  recorded start time must match too.
- [A coder resolves a conflict wrongly] → the task's check runs after
  the turn as for any turn, and the merge commit names the base, so a
  bad resolution fails the gate or shows in review.
- [Reaping a run an `answer` on another host runs] → the event records
  the host; a run answered on another host is left alone.
