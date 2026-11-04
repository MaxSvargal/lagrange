## ADDED Requirements

Reason (`testing/FR-931`): no requirement bounds a change's design today,
and one product's designs are a median of 50 times Lagrange's.

### Requirement: `verification/FR-994` — a design over its limit is reported

When `design_bytes:` is set, the gate SHALL report each open change's
`design.md` that is larger than the limit, naming the file and both sizes.
It SHALL end the step `warned` and SHALL NOT fail the gate on that finding.
`mix gatehouse_openspec.install` SHALL write `design_bytes: 49_152`.

#### Scenario: a large design {#verification/FR-994/S1}
- **WHEN** an open change's `design.md` is 120,000 bytes and `design_bytes:` is 60,000
- **THEN** the step ends `warned` and reports the file with both sizes

#### Scenario: an archived design is not measured {#verification/FR-994/S2}
- **WHEN** a design over the limit sits under `openspec/changes/archive/`
- **THEN** the step reports nothing for it

#### Scenario: an install sets the default limit {#verification/FR-994/S3}
- **WHEN** `mix gatehouse_openspec.install` runs in a project with no `design_bytes:`
- **THEN** `.gatehouse.exs` holds `design_bytes: 49_152`
