## ADDED Requirements

### Requirement: `verification/FR-1422` - a pin bump lists the domain crossings a product already has

`mix gatehouse.domain_boundaries --write` SHALL append to the `boundary:`
exemptions file one row, with the reason `existing at <ref>`, for each file
the `domain_boundaries` step names, and no row for another file. It SHALL
write nothing when the file already holds a row of that reason.
`mix lagrange.upgrade` SHALL run it before its gate on a product whose
gates hold the step. A finding in a file with no row SHALL still fail.

#### Scenario: the existing crossings are listed {#verification/FR-1422/S1}
- **GIVEN** a fixture product with one domain that declares its boundary and one that does not
- **WHEN** `mix gatehouse.domain_boundaries --write` runs
- **THEN** the exemptions file has one row, for the second domain's file, and the step passes

#### Scenario: a new domain is checked {#verification/FR-1422/S2}
- **GIVEN** the product of S1 after the write
- **WHEN** a domain with no boundary is added
- **THEN** the step fails naming its file

#### Scenario: a second write adds nothing {#verification/FR-1422/S3}
- **GIVEN** the product of S2
- **WHEN** the writer runs again
- **THEN** the exemptions file is as it was and the step still fails

#### Scenario: the bump is green {#verification/FR-1422/S4}
- **GIVEN** a fixture product on the product preset whose domains declare no boundary
- **WHEN** `mix lagrange.upgrade` moves it to a ref that carries the step
- **THEN** the upgrade's gate passes and the rows are in the bump's diff
