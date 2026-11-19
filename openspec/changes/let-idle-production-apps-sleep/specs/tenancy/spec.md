## MODIFIED Requirements

### Requirement: `tenancy/FR-012` — an account's plan is one of the sold plans, and every plan but Free pays

A tenant's plan, and an operator's override of it, SHALL be one of the plans
of `billing/FR-008`. The subscription mirror SHALL set the plan the
subscription names. Where the platform needs only whether an account pays
(a production environment's availability), every plan but Free SHALL count
as paying. A paying account's production environment SHALL be always-running
unless its owner chose to let it sleep when idle (`sandbox/FR-329`).

An account recorded on the former paid plan SHALL be moved to Pro, the
nearest sold plan; an account on Free stays on Free. The same move SHALL
apply to overrides, plan caps and plan-scoped profile layers, so no record
is left naming a plan that no longer exists.

#### Scenario: a Business account's production environment stays up {#tenancy/FR-012/S1}

- **WHEN** an account on Business has a production environment
- **THEN** that environment's availability mode is always-running
- **AND** on Free it is on-demand

#### Scenario: a paid account becomes Pro {#tenancy/FR-012/S2}

- **WHEN** the data written before this change holds an account on the former paid plan and one on Free
- **THEN** after the migration the first is on Pro and the second is on Free

#### Scenario: a paid owner who chose sleep gets it {#tenancy/FR-012/S3}

- **WHEN** an account on Pro has a production environment whose owner chose to let it sleep when idle
- **THEN** that environment's availability mode is on-demand
- **AND** a production environment on the same account whose owner did not choose it stays always-running
