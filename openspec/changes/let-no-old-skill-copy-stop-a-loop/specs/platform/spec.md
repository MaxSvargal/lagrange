## ADDED Requirements

### Requirement: `platform/FR-381` - a pin bump carries the product's skill copies

WHEN the product holds `.gatehouse/skills.json`, `mix lagrange.upgrade` SHALL run `mix gatehouse.openspec.skills` for the agents whose folders the record names, at the new pin and before `precommit`, so the copies the product keeps land in the same commit as the pin. A copy edited by hand SHALL fail the step, and with it the upgrade. A product without the record SHALL have no such step.

#### Scenario: a bump refreshes the recorded copies {#platform/FR-381/S1}
- **GIVEN** a product whose `.gatehouse/skills.json` records files under `.claude/skills` and `.agents/skills`
- **WHEN** `mix lagrange.upgrade REF` runs
- **THEN** `gatehouse.openspec.skills` runs once with `--agents agents,claude` at the new pin, before `precommit`

#### Scenario: a product without copies has no such step {#platform/FR-381/S2}
- **GIVEN** a product without `.gatehouse/skills.json`
- **WHEN** `mix lagrange.upgrade REF --dry-run` runs, and again with the record in place
- **THEN** the first plan does not name `gatehouse.openspec.skills` and the second does
