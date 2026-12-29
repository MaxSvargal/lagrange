## ADDED Requirements

### Requirement: `coding-loop/FR-12415` - a gate stamp is judged by the roles it was written from

The stamp check of `coding-loop/FR-2134` SHALL count a stamp as holding the pin when nothing under a package's `priv/ansible`
directory and nothing in `services.env` differs between the stamp's commit and the pin. A stamp whose commit the Lagrange
checkout does not know SHALL stay a finding.

#### Scenario: a landing that changed no role {#coding-loop/FR-12415/S1}
- **GIVEN** a pin taken 90 minutes ago whose commit differs from its parent in no role, and a stamp at that parent
- **WHEN** the health pass runs
- **THEN** it finds no `delivery:stamp:` finding, and finds one when the stamp is older than the last commit that changed a role

#### Scenario: an unknown stamp {#coding-loop/FR-12415/S2}
- **GIVEN** a pin taken 90 minutes ago and a stamp naming a commit the checkout lacks
- **WHEN** the health pass runs
- **THEN** it finds `delivery:stamp:HOST`
