## MODIFIED Requirements

### Requirement: `metering/FR-036` — a tenant's period standing decides the hard limit, and only a plan with no paid overage has one

A tenant's standing for its current period SHALL be its credits used
against the credits it may spend. Those are its plan's included credits
plus the credits left in its unexpired grants (`billing/FR-023`), all read
from metering's period totals and billing's grants. A tenant SHALL be at
its hard limit when its plan bills no overage and its credits used reach
the credits it may spend. A plan bills overage only through a live
subscription whose plan prices overage above zero in the subscription's
currency; a paid plan without one SHALL have a hard limit like a free one.
A plan that bills overage SHALL have no hard limit; its runs are bounded by
their run budgets alone. A past-due tenant keeps its paid plan's terms
(`billing/FR-006`).

#### Scenario: a free tenant past its allowance is at its hard limit {#metering/FR-036/S1}
- **WHEN** a free tenant with no grants has used 30 of its 30 included credits this period
- **THEN** it is at its hard limit, and its standing names the renewal date

#### Scenario: a paid tenant past its allowance is not {#metering/FR-036/S2}
- **WHEN** a tenant subscribed to a plan that prices overage has used more credits than its plan includes
- **THEN** it is not at its hard limit

#### Scenario: a grant moves the hard limit {#metering/FR-036/S3}
- **WHEN** a free tenant has used its 30 included credits and holds a grant with 500 credits left
- **THEN** it is not at its hard limit, and its standing shows 500 credits left

#### Scenario: a paid plan with no overage price stops {#metering/FR-036/S4}
- **WHEN** a tenant subscribed to a paid plan with no overage price, and no grants, has used all its included credits
- **THEN** it is at its hard limit
