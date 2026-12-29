## ADDED Requirements

### Requirement: `deployment/FR-286` — a role variable has one default

No variable SHALL be defaulted in the `defaults/main.yml` of two package roles. The names more than one role reads SHALL be defaulted in the `host_context` role only.

#### Scenario: a name defaulted twice {#deployment/FR-286/S1}
- **GIVEN** the package roles of every package keeping roles
- **WHEN** their defaults are read
- **THEN** no variable name appears in two of them

### Requirement: `deployment/FR-287` — a role reading a host fact depends on the host context

A package role that reads a variable `host_context` defaults SHALL list `host_context` among its `meta/main.yml` dependencies, so the role converged alone sees the generated site's values.

#### Scenario: a role reading a host fact {#deployment/FR-287/S1}
- **GIVEN** a package role whose tasks or templates read `lagrange_product`
- **WHEN** its `meta/main.yml` is read
- **THEN** its dependencies name `host_context`
