## Why

The landing queue's bridge log (`~/orch/trainq/events.log` on the lander
host) holds 62 `SUPERSEDED` events from 2026-11-25 to 2026-11-26, every
one written by a sweep an orchestrator ran by hand: 14 in one second at
01:30:58Z ("descendant; waitpg sweep after rstrain14"), 11 "merged;
mergewave2-1126 report", 11 "landed in express", 8 more "descendant".
Until a sweep runs, a queued entry whose commits a newer entry already
carries, or main already holds, can form a train and be gated again. A
hold names its cause in prose ("gapfix4-1126 finds the fix"), and the one
`UNHELD` of those days came by hand after its cause had landed
("loopaudit landed in lf2x5-1125").

`Gatehouse.OpenSpec.Land.enqueue/3` writes an entry with its branch,
change, head and lane and looks at no other entry
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43`);
`coding-loop/FR-850` of `keep-one-train-in-flight` holds what fails and
requeues what was never judged, but says nothing of entries that a later
entry or a landing makes redundant, or of when a hold ends.

## What Changes

- **Queueing supersedes the ancestors (`coding-loop/FR-953`).** When an
  entry is queued, every queued or held entry of the same repository
  whose head is an ancestor of the new head is superseded in the same
  call, recorded with the new entry and the reason `descendant`; before
  each train forms, an entry whose head is an ancestor of the base's
  `main` is dropped with the reason `merged`.
- **A hold names its cause as a ref and lifts when it lands
  (`coding-loop/FR-954`).** A hold may name a branch, a commit or a
  change as its cause; after each landing (train or express) the lander
  lifts every hold whose cause main now contains, requeues the entry at
  its old place and records `unheld` with the landing that freed it. A
  hold with a prose cause only stays until lifted by hand, as today.

## Non-Goals

- Which entries form a train, the cap, bisection: `keep-one-train-in-flight`.
- Holds an agent's diff places or lifts: `verification/FR-1272`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-953` and `coding-loop/FR-954` (added); they
  extend `coding-loop/FR-850`.

## Impact

- gatehouse_openspec: `Gatehouse.OpenSpec.Land.enqueue/3`, the lander's
  store (`Gatehouse.OpenSpec.Land.Store`) and the landing pass of
  `keep-one-train-in-flight`.
- The bridge `~/orch/trainq.sh` keeps its sweeps until the lander runs
  trains (orchestrator act, not a repository file).

## Metric

MEASURED baseline: 62 supersedes and 1 lift by hand in two days, the
largest batch 14 entries at once, 11 merged entries kept until a report
named them. Target: 0 hand supersedes and 0 hand lifts for causes given
as refs over three days of landings; no train forms with an entry whose
head main or another queued entry already holds. Gate minutes saved:
none directly; a stale entry in a train costs a gate of about 40 min
when it goes red alone. The gate proves it: task 2.1 counts the events
by author over three days; falsified by any hand `SUPERSEDED` of a
`descendant` or `merged` entry.
