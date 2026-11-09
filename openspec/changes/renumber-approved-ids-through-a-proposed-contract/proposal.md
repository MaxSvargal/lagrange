## Why

Lanes that renumber a colliding id in an approved change edit its
`contract.yaml` by hand. `contract.yaml` of an approved change is
read-only to agents, and the edit bypasses approval: nothing checks
that the hand edit renamed ids and changed nothing else. The platform
offers no lawful path instead.

- `hand-back-a-lane-after-a-trial-merge` `verification/FR-1031/S2`
  makes the trial merge fail on an approved id taken and renumber
  nothing (its design D3, "Renumber drafts, never approved work").
  Under `Gatehouse.OpenSpec.Ids.collisions/1` the change with the later
  `created:` renumbers, so an approved change cut the same day as a
  draft can be the one that must move, and the lane has no way to.
- `remove-the-places-agents-get-stuck` `verification/FR-1103` adds
  `--reapprove` for in-progress changes only, with every approval
  condition and a person or orchestrator actor. A pure id rename then
  waits on the same full review as a contract rewrite.
- `reserve-requirement-ids-for-each-lane` `verification/FR-1105` makes
  `id_next` reserve ids per branch, which lowers new collisions but
  does not move the ones already on approved changes.

## What Changes

- Renumbering an approved or in-progress change writes the renamed
  contract to `proposed/contract.yaml` and renames ids in the change's
  specs, tasks and the lane's tests; it never writes `contract.yaml`.
  Drafts renumber as today.
- The approval task gains `--ids-only`: it accepts a proposed contract
  that differs from `contract.yaml` only by an id map equal to the
  renames in the change's spec headings. The orchestrator may run it;
  the status stays as it was; anything beyond the id map is refused
  with the first differing line.
- `verification/FR-1031` is MODIFIED (SCR-001, accepted): S2 replaces
  "fails ... and renumbers nothing" with "renumbers through the
  proposed contract and queues an ids-only approval".

## Non-Goals

- Renumbering archived changes or ids a spec under `openspec/specs/`
  holds. Those stay fixed.
- Letting an agent actor approve anything. `--ids-only` keeps the actor
  rules of `Gatehouse.OpenSpec.Approve`.
- A new collision rule. Who renumbers stays as `Ids.collisions/1`
  decides.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1111` and `verification/FR-1112`;
  modifies `verification/FR-1031` (S2 defers to FR-1111).

## Impact

- `gatehouse_openspec`: the renumbering module of
  `hand-back-a-lane-after-a-trial-merge` task 2.3,
  `Gatehouse.OpenSpec.Approve` (an `:ids_only` option), its mix task
  (`--ids-only`), `Gatehouse.OpenSpec.PersonQueue` (the queued approval
  names the id map).
- `hand-back-a-lane-after-a-trial-merge`: SCR-001 against
  `verification/FR-1031/S2`.

## Consumers

- Axonn, Reelsberry, RESHER: their lanes stop hand-editing approved
  contracts; an orchestrator approves the id map. Cost: none in code.
