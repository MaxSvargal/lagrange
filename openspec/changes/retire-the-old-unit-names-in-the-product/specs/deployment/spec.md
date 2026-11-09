## ADDED Requirements

### Requirement: `deployment/FR-288` — package roles name no product's old units

No package role, scenario or test SHALL name a product's pre-rename unit or link. A product that needs its own old names removed SHALL do so in a product role, once, recorded by a marker it writes.

#### Scenario: the old-name rows are gone {#deployment/FR-288/S1}
- **GIVEN** `ops/baselines/old_names.tsv`
- **WHEN** it is read
- **THEN** no row names a file under `packages/lagrange_host/priv/ansible/roles/` with the reason "the old-name links and units a converge removes"
