## ADDED Requirements

### Requirement: `verification/FR-1395` - approval derives a missing proposed contract

When `mix gatehouse.openspec.approve` approves a change that has tasks and no
`proposed/contract.yaml`, it SHALL first write one with `status: draft`, the
change's level, version 1, empty `requires` and `resources`, and one scenario
per scenario id in the change's spec deltas, whose test path and app it reads
from the Verify line of the task that names that scenario. It SHALL print the
file it wrote. A scenario that no Verify line places SHALL be named with its
id in the refusal, and the change SHALL stay unapproved with the derived file
in place.

#### Scenario: a change with placeable scenarios is approved {#verification/FR-1395/S1}
- **GIVEN** a draft with tasks, no `proposed/contract.yaml`, two scenarios, and a task whose Verify line runs `packages/demo/test/demo_test.exs`
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** it is approved, and its contract lists both scenario ids with test `test/demo_test.exs` and app `demo`

#### Scenario: an unplaced scenario is named {#verification/FR-1395/S2}
- **GIVEN** the same draft where one scenario is named by no task
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** it is not approved, the refusal names that scenario's id, and the derived file holds the other scenario
