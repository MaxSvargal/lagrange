# SCR-001: task 1.2 writes through `Gatehouse.LaneReport`, which does not exist yet

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: order 1.2 after `start-and-hand-back-a-lane-by-command` task 2.1, and run it once `Gatehouse.LaneReport` is on the base; no text change.

Covers: openspec/changes/land-every-lane-through-one-queue/tasks.md#1.2

## Trigger

Signature: missing dependency
Criterion: `coding-loop/FR-155/S4`, task 1.2
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

Task 1.2: "Then return a failed entry, write its step and first finding
through `Gatehouse.LaneReport`, and go on to the next." Scenario
`coding-loop/FR-155/S4`: "A's lane report names the step and the
finding". The requirement points the finding at the lane's report of
`coding-loop/FR-153`.

## Why the loop cannot satisfy it

`Gatehouse.LaneReport` and the report file `lagrange/handback.json` are
added by `start-and-hand-back-a-lane-by-command` task 2.1, which is open:
on base `515ab7ee` no module, file or writer of the lane report exists.
Writing a stand-in report here would claim that change's module and file
layout, which a later lane of that change would then collide with. The
oracle of S4 ("A's report holds the step and the finding") cannot be
checked against a report nobody defines yet.

## Fault layer

Plan (task order across changes)

## Proposed replacement

No spec or contract text changes. Task 1.2 waits until
`start-and-hand-back-a-lane-by-command` 2.1 lands `Gatehouse.LaneReport`
on the base, then runs as written. Until then the lander of task 1.1
logs a failed entry with its step and finding in the land log
(`log.jsonl`, shown by `mix gatehouse.land status`) and stops with the
entry still queued, which is the fault 1.2's test is written to catch.

## Behavior change?

**NO**

The order of work changes; the required behaviour does not.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] none (task 1.2 runs unchanged once its dependency lands)

## Alternatives considered

- Add a minimal `Gatehouse.LaneReport` in this change: rejected, it is
  the other change's module and its design D3 and D4 fix its fields and
  path; two writers of one file would diverge.
- Write the finding only to the land log and tick 1.2: rejected, S4's
  oracle names the lane report.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; Gatehouse.LaneReport is on main since 989a757398 (2026-11-15, start-and-hand-back-a-lane-by-command), so the dependency the request waited for has landed and task 1.2 runs as written; no text changes.
Superseded-by: commit 989a757398 (Write coding-loop/FR-153/S2 and S4 first)
