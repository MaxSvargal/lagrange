## ADDED Requirements

### Requirement: `deployment/FR-1945` - the platform gate lints every host file the generator writes

Lagrange's gate SHALL render the full host tree of a fixture product
through `LagrangeHost.Playbook`, writing every generated file kind, and
SHALL lint it with `ansible-lint` at the production profile and the
platform's `.ansible-lint`, excluding no generated file. A finding SHALL
fail the gate naming the generated file, the rule and the line. A
generated file kind the fixture does not render SHALL fail the gate.

#### Scenario: a generated list breaks a lint rule {#deployment/FR-1945/S1}
- **GIVEN** a playbook whose `allocation.yml` writes `domains: ["a.test"]` for a fixture product with tenants
- **WHEN** the gate's lint of the generated tree runs
- **THEN** it fails naming `group_vars/all/allocation.yml`, `yaml[commas]` and the line

#### Scenario: a generated file the fixture misses {#deployment/FR-1945/S2}
- **GIVEN** a fixture product without an extension
- **WHEN** the gate's lint of the generated tree runs
- **THEN** it fails naming `group_vars/all/extensions.yml` as not rendered
