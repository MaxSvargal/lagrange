## MODIFIED Requirements

### Requirement: `tenancy/FR-012` — an account's plan is one of the sold plans, and every plan but Free pays

A tenant's plan, and an operator's override of it, SHALL be one of the plans
of `billing/FR-008`. The subscription mirror SHALL set the plan the
subscription names. Where the platform needs only whether an account pays
(a production environment's availability), every plan but Free SHALL count
as paying. A paying account's production environment SHALL be always-running;
the platform may still stop it while it is idle to make room for a start
(`sandbox/FR-329`), and its next request starts it again (`sandbox/FR-334`).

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

#### Scenario: an idle paid app gives way to an active free user {#tenancy/FR-012/S3}

- **GIVEN** a full gateway holding an idle production sandbox of a Pro account and nothing lower to stop
- **WHEN** a Free account's sandbox starts there
- **THEN** the Pro sandbox is stopped and the Free one is placed
- **AND** the Pro environment's availability mode stays always-running
