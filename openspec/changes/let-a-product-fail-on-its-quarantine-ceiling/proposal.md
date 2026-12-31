# Let a product fail on its quarantine ceiling

## Why
A count of quarantined tests over the suite's row is only printed (`testing/FR-059`). A product whose ceiling is 0 needs the step to fail, and keeps a counter of its own for that.

## What Changes
- `tests: [quarantine_ceiling: :fail]` makes the `quarantine` step fail on a count over the row. The default, `:report`, is what the step does now.

## Non-Goals
- No change to this repository's own gates or to any other ceiling.
- `@tag :skip` is not a quarantine and is not counted.

## Capabilities
### New Capabilities
None.
### Modified Capabilities
- `testing`: `testing/FR-12289` is new.

## Consumers
1. A product with such a counter of its own (`../resher`, its change 183, task 1.5), which deletes it.
2. `gatehouse` itself: the step and its task are the ones it already ships.

Cost: one setting.
Escape hatch: the default, `:report`.

## Impact
`Gatehouse.Tests.Quarantine.main/2`, one key of the `tests:` section, which changes no test's key.

## Metric
| metric | now | target | where read |
|---|---|---|---|
| quarantined_tests_over_the_ceiling | printed | 0 | the `quarantine` step of the product |
