## Why

The owner asked on 2026-11-25 for proposals to move the orchestrator's routine into the platform and hand it to the steward. A lane that meets a person-only step (an archive, a change request decision, a moved task tick) prepares it as patches with an `accept.sh` script; the orchestrator reviews it, runs the script as the person under standing permission 13, and requeues the branch ("KITCLOSE-DONE: review, run its accept.sh as person (SP13), confirm the queue entry"). MEASURED 2026-11-25: 9 lane work directories of dev2 hold an `accept.sh`, none under a change's `person/` directory; since 2026-11-22 the orchestrator logged 90 rows of person accepts and grant-13 decisions, by its own count 38 person accepts (lane stewardize-1125, `~/orch/stewardize-1125.md`). Nothing lists the pending ones; the orchestrator tracks them in its holds register.

Approved `queue-every-persons-decision-in-one-place` puts a person-only action under `openspec/changes/<change>/person/` with a manifest (`openspec/changes/queue-every-persons-decision-in-one-place/proposal.md:38`) and lists the pending ones on the base and every lane branch with `mix gatehouse.needs_person` (`openspec/changes/queue-every-persons-decision-in-one-place/proposal.md:46`). The list is read by whoever runs it; nobody is told when an item appears, an item prepared on a tip that has since moved is not marked, and a cleared item does not move its branch on. The steward must never clear one: a person step is on its not-granted list (this lane's draft `read-the-stewards-standing-grants-from-one-table`).

## What Changes

- **`coding-loop/FR-913`: the steward routes each pending person item to the person or a granted session, and never clears it.** Under a grant of kind `person_route` (`coding-loop/FR-904`), each pass reads the pending items of `mix gatehouse.needs_person` and opens one item per person file, keyed by branch and file, addressed to the person; when a grant `to: orchestrator` lists `person_clear` for the item's repository, the item also names that grant and is shown to the orchestrator session. An optional manifest line `Expect-Tip: SHA` marks an item stale when the branch tip has moved past it, and the item then asks the lane to refresh its patches. A lane report that names an `accept.sh` outside a `person/` directory opens one orchestrator item naming the lane. The steward runs no person file's command, applies no patch and writes no commit with `Approved-By: person`.
- **`coding-loop/FR-914`: a cleared person item moves its branch on.** When the branch gains the commit that answers the item (a person commit covering the file, as `verification/FR-1119` reads an answer), the steward closes the item and, under a grant of kind `queue`, puts the branch on the landing intake again. An item open past its manifest's `Due:` is named in the steward's daily digest with its age. `mix lagrange.loop steward --person` lists the open items with branch, file, grant, age and stale mark.

## Non-Goals

- Clearing a person step by any steward grant: `coding-loop/FR-905` forbids it.
- The person file format and the cross-branch listing: approved `verification/FR-1118` and `FR-1119`.
- Writing accept scripts: a lane writes person files; this change only says when one is outside `person/`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-913` and `coding-loop/FR-914`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/steward/person_steps.ex` (new): the read of the pending list, the items, the stale mark and the requeue.
- `packages/lagrange_loop/lib/lagrange/loop/steward.ex`: the person pass.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `steward --person`.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`: a person step goes under `person/` with `Expect-Tip:`, never as a loose script.
- Tests: `packages/lagrange_loop/test/lagrange/loop/steward_person_steps_test.exs` (new).

The app touched is `lagrange_loop`; the modules are `PersonSteps` and `Steward`.

## Consumers

- The person and the orchestrator session, through `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`.
  Cost: one list to read instead of a register and lane reports.
  Escape hatch: `mix gatehouse.needs_person` stays the raw listing.
- Lane agents, through `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`.
  Cost: a person step is written as a person file with a manifest instead of a free script.
  Escape hatch: a loose script still works by hand and opens an item saying so.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Pending person steps outside one list | 9 accept scripts on dev2 | 0 |
| Person-step tracking rows the orchestrator logs per day | 22 (90 rows, 2026-11-22 to 11-25) | the clears it is granted only |
| Minutes from a person commit to the branch back on the landing intake | one orchestrator cycle | one steward pass (5) |
