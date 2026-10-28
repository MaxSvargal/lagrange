## MODIFIED Requirements

### Requirement: `platform/FR-012` — platform contexts reference only lower ranks

Every context `ops/contexts.exs` places at layer `:l1` SHALL declare an
integer `rank`. A reference from an L1 context to an L1 context of equal
or higher rank SHALL be an upward edge, and the domain graph check SHALL
fail while any upward edge exists.

#### Scenario: an upward reference is reported {#platform/FR-012/S1}
- **WHEN** the graph holds a reference from Tenancy to Billing and Tenancy ranks below Billing
- **THEN** `Gatehouse.Graph.Contexts.upward/2` returns that edge with its count

#### Scenario: every platform context is ranked {#platform/FR-012/S2}
- **WHEN** `ops/contexts.exs` is read
- **THEN** every `:l1` context has an integer rank

#### Scenario: the platform graph has no upward edge {#platform/FR-012/S3}
- **WHEN** the platform's references are measured
- **THEN** no L1 context references an L1 context of equal or higher rank

### Requirement: `platform/FR-031` — each context's listed exports have a ceiling that only goes down

Each context SHALL have a ceiling on the number of exports it lists,
committed in the file `graph: [ceilings:]` names in `.gatehouse.exs`.
`mix gatehouse.graph` SHALL report a context that lists more or fewer
exports than its ceiling, naming the context and both numbers, until the
ceiling is set to the new count. A context without a ceiling SHALL be
reported the same way.

#### Scenario: a context above its ceiling fails {#platform/FR-031/S1}
- **WHEN** a context lists one export more than its ceiling
- **THEN** the check reports that context with its count and its ceiling

#### Scenario: a context below its ceiling fails until the ceiling is lowered {#platform/FR-031/S2}
- **WHEN** a context lists fewer exports than its ceiling
- **THEN** the check reports that context with its count and its ceiling until the ceiling is lowered to its count

#### Scenario: the tree matches its ceilings {#platform/FR-031/S3}
- **WHEN** the committed ceilings are compared with the listed exports
- **THEN** every context has a ceiling equal to its count
