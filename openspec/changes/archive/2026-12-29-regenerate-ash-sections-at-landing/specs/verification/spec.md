## ADDED Requirements

### Requirement: `verification/FR-9201` - the readonly step passes a regenerated Ash section

The `readonly` step SHALL pass, for every actor, a read-only
`<root>/specs/<capability>/contract.md` whose working-tree content outside its
first `ash-derived` region equals the base's, both holding the region, and
whose whole content equals what `Gatehouse.OpenSpec.AshSync` renders there
from the tree's Ash domains, recomputed by the step. Every other change to the
file SHALL stay a finding, and a file the step cannot judge SHALL stay a
finding.

#### Scenario: a regenerated Ash section passes {#verification/FR-9201/S1}
- **GIVEN** `readonly:` holding `openspec/specs/**` and a base whose `contract.md` region of `sales-orders` is stale
- **WHEN** an agent's diff is what `mix gatehouse.openspec.ash_sync` writes and the step runs
- **THEN** it passes

#### Scenario: a line outside the region is refused {#verification/FR-9201/S2}
- **GIVEN** the base of S1
- **WHEN** the diff regenerates the region and also changes a hand-written line of the file
- **THEN** the step blocks naming the file

#### Scenario: a hand-edited region is refused {#verification/FR-9201/S3}
- **GIVEN** a base whose region is current
- **WHEN** the diff changes a line inside the region to text the sync does not render
- **THEN** the step blocks naming the file
