## ADDED Requirements

### Requirement: `deployment/FR-12313` - a gc the scratch sweep could not start is missed, not failed

The scratch sweep (`deployment/FR-357`) SHALL start each checkout's `gc` with no wait for a check seat. A `gc` that found no
seat and no build of its dependencies SHALL be named in a notice-level line and SHALL NOT fail the sweep, until the
checkout's `gc` was missed for over 24 hours, counted from the first miss after its last run: from then on each miss SHALL
be a warning that names the checkout, and the sweep SHALL exit 1. Every other checkout's `gc` SHALL still run.

#### Scenario: a missed gc is a notice {#deployment/FR-12313/S1}
- **GIVEN** two Mix checkouts, the `gc` of one finding no seat and no build
- **WHEN** the sweep runs
- **THEN** it exits 0, names that checkout as skipped and runs `gc` in the other

#### Scenario: a gc missed for over a day fails the sweep {#deployment/FR-12313/S2}
- **GIVEN** a checkout whose `gc` was first missed 25 hours ago
- **WHEN** the sweep misses it again, then runs it, then misses it once more
- **THEN** the first sweep exits 1 naming the checkout, and the two later ones exit 0
