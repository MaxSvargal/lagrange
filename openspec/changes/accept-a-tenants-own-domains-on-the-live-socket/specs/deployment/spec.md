## ADDED Requirements

### Requirement: `deployment/FR-521` — each slot's environment carries its tenant row's domains

The platform role SHALL write `LAGRANGE_DOMAINS` into each slot's environment file as the tenant ledger row's `domains`, comma-joined in row order, when the row lists at least one domain. It SHALL write no such line for a row without domains.

#### Scenario: a row with three domains {#deployment/FR-521/S1}
- **GIVEN** a ledger row with `domains: [reelsberry.com, www.reelsberry.com, reelsberry.axonn.io]`
- **WHEN** `slot.env.j2` is rendered for slot `a`
- **THEN** it holds the line `LAGRANGE_DOMAINS=reelsberry.com,www.reelsberry.com,reelsberry.axonn.io`

#### Scenario: a row without domains {#deployment/FR-521/S2}
- **GIVEN** a ledger row with no `domains`
- **WHEN** `slot.env.j2` is rendered for slot `a`
- **THEN** it holds no `LAGRANGE_DOMAINS` line
