## ADDED Requirements

### Requirement: `metering/FR-039` — covered consumption is not counted twice

A consumption record for work a credit reservation covers SHALL name that reservation. A named
record SHALL not count toward the tenant's credits used, and SHALL keep its units and cost for
margin and tracing. The included credits a reservation settled SHALL count toward credits used.
A tenant's standing SHALL report held credits apart from credits used.

#### Scenario: a covered call counts once {#metering/FR-039/S1}
- **GIVEN** a reservation of 50 from included credits, and a consumption record naming it, worth 38 credits
- **WHEN** the reservation settles at 40 and closes
- **THEN** the tenant's credits used rise by 40, and the record's cost is still on the margin report

#### Scenario: standing shows what is held {#metering/FR-039/S2}
- **GIVEN** a tenant with an open reservation of 30
- **WHEN** its standing is read
- **THEN** it reports 30 held, and credits left are 30 lower than with no reservation

## MODIFIED Requirements

### Requirement: `metering/FR-036` — a tenant's period standing decides the hard limit, and only a plan with no paid overage has one

A tenant's standing for its current period SHALL be its credits used
against the credits it may spend. Those are its plan's included credits
plus the credits left in its unexpired grants (`billing/FR-023`), all read
from metering's period totals and billing's grants. A tenant SHALL be at
its hard limit when its plan bills no overage and its credits used reach
the credits it may spend. A plan bills overage only when it names an overage
price, whether or not it is paid. A plan that bills overage SHALL have no hard
limit; its runs are bounded by their run budgets alone. A past-due tenant
keeps its paid plan's terms (`billing/FR-006`).

#### Scenario: a free tenant past its allowance is at its hard limit {#metering/FR-036/S1}
- **WHEN** a free tenant with no grants has used 30 of its 30 included credits this period
- **THEN** it is at its hard limit, and its standing names the renewal date

#### Scenario: a paid tenant past its allowance is not {#metering/FR-036/S2}
- **WHEN** a pro tenant on a plan with an overage price has used more credits than its plan includes
- **THEN** it is not at its hard limit

#### Scenario: a grant moves the hard limit {#metering/FR-036/S3}
- **WHEN** a free tenant has used its 30 included credits and holds a grant with 500 credits left
- **THEN** it is not at its hard limit, and its standing shows 500 credits left

#### Scenario: a paid plan with no overage price stops {#metering/FR-036/S4}
- **GIVEN** a paid tenant whose plan names no overage price, with no grants, past its included credits
- **WHEN** its standing is read and a model call is about to start
- **THEN** it is at its hard limit, the call does not start, and no overage is counted

#### Scenario: a plan that can never stop is named at boot {#metering/FR-036/S5}
- **GIVEN** a paid plan with no overage price and no included credits row
- **WHEN** the release's boot checks run
- **THEN** a warning names the plan, and its tenants' included credits read as zero
