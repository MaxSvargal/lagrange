## Context

The lander's queue is a store of entries (`enqueue/3`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43`).
Until `keep-one-train-in-flight` runs trains, the bridge script does the
same with files and sweeps by hand. The ancestry the sweeps judge is a
git fact (`git merge-base --is-ancestor`), so the lander can judge it
itself.

## Evidence

`~/orch/trainq/events.log`, 2026-11-24T15:33Z to 2026-11-26T06:15Z,
counted by the reason in parentheses of each `SUPERSEDED` line:

| reason | events |
|---|---|
| descendant; waitpg sweep after rstrain14 | 14 |
| merged; mergewave2-1126 report | 11 |
| descendant | 8 |
| landed in express (lf2x1b, lf2x2, lf2x4, lf2x5) | 11 |
| other (same commits rebuilt, carries it, held moves) | 18 |

By hour: 15 at 01Z and 17 at 02Z on 2026-11-26, the hours an
orchestrator swept. Holds: `HELD 20261126T002826-lane_gapfix3-1126 by
orchestrator: ... gapfix4-1126 finds the compliant fix` and the like;
one `UNHELD 20261125T150402-lane_auditb1-1125 by orchestrator: ...
loopaudit landed in lf2x5-1125` at 02:37:00Z.

## Decisions

**D1. Supersede on ancestry only.** An entry is superseded when its head
is an ancestor of the new head; one that only shares a change is not,
since its commits may differ. Alternative: supersede by change name.
Rejected: two lanes of one change are legal (`coding-loop/FR-241`
allows one claim, not one branch over time).

**D2. A cause is a ref or prose.** A ref is checked after each landing
with one ancestry test; prose stays a person's call.

## Risks

- A force-pushed lane branch can make an old head no ancestor: it is
  then kept, as today, and the sweep by hand still applies.
