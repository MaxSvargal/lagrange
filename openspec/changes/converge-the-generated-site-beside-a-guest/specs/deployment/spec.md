## ADDED Requirements

### Requirement: `deployment/FR-285` — a generated owner-and-guest site converges twice with no drift

The package SHALL keep a scenario that generates `site.yml` for a product whose host configuration names a guest, converges it on a clean container, converges it again, and runs the drift check against the same tree. The second converge SHALL report no changed task, and the drift check SHALL report no finding. Roles tagged `runtime` MAY be skipped.

#### Scenario: an owner naming a guest {#deployment/FR-285/S1}
- **GIVEN** a fixture product whose `ops/host.exs` names one guest, and its generated `site.yml`
- **WHEN** the site is converged on a clean container, then converged again, then checked for drift
- **THEN** the first converge succeeds, the second reports `changed=0`, and the drift summary has no finding
