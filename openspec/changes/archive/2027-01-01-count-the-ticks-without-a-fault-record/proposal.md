# Count the ticks without a fault record

## Why
The task ledger (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:65`) judges only the ticks a diff adds, so a product cannot hold the number of older ticked tasks with no fault record: one product counts them in a script of its own. The no-behavior marker (`packages/gatehouse_openspec/lib/gatehouse/open_spec/tier.ex:148`), too, has only the spellings built into the package.

## What Changes
- `openspec: [unrecorded_ceiling:]` names a file with a number. The `task_ledger` step counts the ticked tasks of the tree that hold neither a `Fault-injection:` line nor a no-behavior marker, and gives a finding above that number.
- `openspec: [no_behavior:]` lists further words that open the marker, for every reader of it.

## Non-Goals
- The built-in spellings of `spec-process/FR-006` stay.
- No ceiling in this repository's own settings.

## Capabilities
### New Capabilities
None.
### Modified Capabilities
- `verification`: `verification/FR-12284` is new.

## Consumers
1. A product with such a counter of its own (`../resher`, its change 183, task 3.9), which deletes it.
2. `gatehouse_openspec` itself: every reader of the marker goes through `Gatehouse.OpenSpec.Tier.no_behavior/1`.

Cost: two settings.
Escape hatch: both are off by default.

## Impact
`Gatehouse.OpenSpec.TaskLedger`, `Gatehouse.OpenSpec.Tier`, two keys of the `openspec:` section. A raise of the ceiling file is caught by the `bookkeeping` step, whose default holds every `**/*.ceiling` to fall.

## Metric
| metric | now | target | where read |
|---|---|---|---|
| ticked_tasks_without_a_fault_record | counted by a product's script | never above the product's ceiling | the ceiling file of the product |
