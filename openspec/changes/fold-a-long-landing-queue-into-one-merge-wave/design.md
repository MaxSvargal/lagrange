## Context

The lander forms a train from the whole queue (`keep-one-train-in-flight`
D2) and holds what conflicts (D3). With 3 lanes per train in the bridge and
24 to 30 entries queued, the wait is hours, and every conflict is a hold
that a person or a merge lane repairs. The orchestrator already solves it
by hand: one merge lane merges many lanes, resolves the conflicting pairs
with a session that knows both sides, and queues one branch. This change
moves that into the land path.

## Goals / Non-Goals

Goals: fewer trains per landed lane, no hand supersede of redundant entries
(the sibling change), conflicts between queued lanes resolved once by a
session that sees both sides' tasks. Non-goals: see proposal.md.

## Targets

Measured from the land log by `mix gatehouse.land status` (`coding-loop/FR-960`),
over any 24 hours with a queue of more than `wave_over` entries:

| Figure | Baseline 2026-11-26 | Target | How measured |
|---|---|---|---|
| Queue wait per landed lane, median minutes | hours: the entries of 2026-11-25 08:36Z to 17:00Z were still queued at 02:37Z on 11-26, 9 to 18 h | 180 or less with 30 queued | `queue_cost` rows: first queued time to the landing |
| Trains per landed lane | 10 trains formed for 8 lanes landed by trains, 1.25, none carrying more than 3 | 0.35 or less (a wave of 6 or more lanes per train) | `flight` rows over landed lanes |
| Hand supersedes per day | 42 `SUPERSEDED` rows on 11-26, 28 of them with reasons the lander can judge (`descendant`, `merged`, `landed in express`) | 0 for those reasons | `superseded` rows whose actor is a person, in the last 24 hours |

The targets are the person's to set when approving; the figures are what
the change makes measurable.

## Decisions

### D1. The wave former

`Gatehouse.OpenSpec.Land.Wave.form/3` builds the wave in a throwaway
worktree on `main`. For each unheld entry, oldest first, it runs
`git merge-tree --write-tree WAVE_TREE_COMMIT ENTRY_HEAD`; exit 0 gives a
new wave commit (`git merge` of the entry into the wave branch, so the
history is the one a train would make), exit 1 sets the entry aside with
the paths of the `CONFLICT` lines and the last wave entry whose changed
files include them (`git log --format=%H -n 1 WAVE -- PATH`). The scan is
linear in the queue, with no pairwise forecast: the wave's own merge is
the judge, and the order decides who is set aside, which keeps old entries
in and moves the cost to the newest lane. `wave_over` of 2 follows the owner's rule of 2026-11-24 (one train for
every green lane of a wave); a queue of one or two entries forms a train as
before, so a calm queue changes nothing.

### D2. The merge session

Set-aside entries are grouped by the wave entry they conflict with. One
session per group runs through the loop's runner (`Lagrange.Loop.Runner`),
a turn on a worktree of the wave branch with the prompt: paths, both heads,
and the task lists of the change of each entry (`tasks.md` with the ticked
tasks) so the session knows what each side meant to do. It merges the
entries into the wave branch and commits. The check after it is
deterministic: no `<<<<<<<` or `>>>>>>>` line in the tree, the merge commit
has both heads as ancestors, and every file either side changed exists in
the tree or is named deleted by one side. A session is one model turn, so `wave_sessions` bounds the spend, and it
runs on the mechanical tier of the loop's settings (a merge, not a design);
a cluster whose conflict is only in files of one entry's own change gets no
session and is set aside for that entry's lane to merge `main` itself; a session that
fails holds its cluster only (`merge-session`), leaving the wave smaller
not red.

### D3. One train

The wave is a train: same flight record, approvals once per change,
rehearsal set over the union, one prepush (`keep-one-train-in-flight`
D1, D5, D8). The new part is the unit of the bisection of `coding-loop/FR-456`:
the entry, with a resolved cluster counted as one entry, because a half
that contains one side of a conflict resolution does not exist as a tree
the session made.

### D4. The figures

`flight` rows come from the flight record the train already writes; one
`queue_cost` row is appended at the landing with `entry`, `first_queued`,
`landed_at` and `flight`. `status` reads the last 24 hours of the land log.
A `superseded` row has an `actor`; `lander` rows are the lander's own
judgment of `coding-loop/FR-953`.

## Risks / Trade-offs

- A 30-entry wave is one long prepush, and a red one costs more than a
  3-entry train. Bisection bounds it to log2(30) proofs; the proof time of
  a wave of 30 on this host (about 70 min for 3) is the unknown, and the
  speed changes of `gatespeed2-1126` lower it. A person may lower
  `wave_over` or cap the wave.
- The merge session is model work inside the land path, spent on conflicts
  the orchestrator spent by hand today. A wrong resolution is caught by the
  prepush, not by the session's check; the check is only structural.
- Oldest-first puts the cost of a conflict on the newest lane. That lane is
  the likeliest to have been written against the older ones.

## Open Questions

- Whether a wave may exceed `coding-loop/FR-457`'s K of 8 as a train may in
  `keep-one-train-in-flight` D2 (recommended: yes, the owner's rule is one
  train for the whole queue).
- Whether the merge session may touch an approved spec or a contract that
  two lanes both edited (recommended: no; such a cluster is held with
  `merge-session` and goes to the person, the escalation rule of the
  orchestrator).

## Evidence

MEASURED 2026-11-26 by this agent (dev1 lane wavedraft-1126), from the
orchestrator's `~/orch/trainq/events.log` (dev2, read with `sudo -n -u dev2
cat`, 599 lines, 182 Lagrange lines of 2026-11-26 up to 09:01Z) and
`origin/main` at `c3635b754`.

| Fact | Value |
|---|---|
| Queue length at forming | `waiting=30` (03:42Z), 27, 24, 22, 24, 24, 24, 24, 23 (08:59Z) |
| Trains formed / landed | 10 FORMED (`train38` to `train46`, `train44` twice), 4 LANDED by `train38`, `39`, `40`, `44`, plus 4 express chains (`lf2x1b`, `lf2x3`, `lf2x4`, `lf2x5`) |
| Lanes per train | 3, 3, 1, 2, 2, 1, 1, 1, 1, 1 in FORMED order (`max_lanes=3` from 06:30:13Z) |
| Train time, FORMED to LANDED | 67, 99, 68 and 65 minutes, mean about 75 |
| Conflicts | 5 `CONFLICT` and 2 `SPEC-CONFLICT` rows: `train40` (`red35-slotownm`, `derive2d`), `train41` (`mergewave2`), `train42` (`console2`), `train45` (`mergewave2b`, `testoff3`), `train46` (`silence2b`, `unitfix3`) |
| Hand merge lanes | `mergewave2` (11 lanes superseded "merged; mergewave2-1126 report" at 02:37:00Z), `mergewave2b`, `mergewave3`, `mergewave4` |
| `SUPERSEDED` rows | 42 on 11-26 for Lagrange, written by the orchestrator's scripts and sweeps (the log names no other writer): 11 merged into mergewave2, 9 landed in express, 8 descendant, 14 other |
| Oldest wait | `20261125T083647-lane_speedtails-1125` queued 08:36Z on 11-25, superseded 02:37Z on 11-26, 18 hours |

The 24 to 30 entries drained at about 1.25 trains per landed lane and 1 to
3 lanes per train. The 8 lanes that landed in `train38`, `train39`, `train40` and `train44`
were queued together with the 22 or more that waited, and each conflict
row above is the case a merge session would take; this agent did not
re-run the queue to count the waves it would have formed.

MEASURED 2026-12-04 by lane lgasyncrev-1204 on the RESHER conveyor of 130
(`~dev2/orch/rswave/events.log`, window 2026-12-02T14:21Z to
2026-12-04T14:21Z): the conveyor's batch merges every ready head onto main
and skips one whose merge conflicts (runner.sh line 199); nothing resolves the
skip. `rsbatch-12041410` formed with `heads=17 skipped=69` (the count also
holds heads missing from the batch clone, runner.sh line 197). 79 ready heads
are not on main, median age 1862 minutes, oldest 2962. Review:
`/home/dev1/lanes/rs1202/review-async-1204.md`, F4 item 5.

## Decisions Log

- 2026-11-30, orchestrator, by the owner's standing rule to take the
  orchestrator's picks: a wave may exceed K of 8 (`coding-loop/FR-457`),
  the owner's rule is one train for the whole queue; a merge session never
  touches an approved spec or a `contract.yaml`, such a cluster is held
  with `merge-session` and goes to the person.
- 2026-11-30, orchestrator review: `wave_over` default 2 (was 6), hotfix
  waves added to `coding-loop/FR-957`, the live path is the tracked
  `lagrange-trainq` first (task 1.0), merge sessions on the mechanical tier.
