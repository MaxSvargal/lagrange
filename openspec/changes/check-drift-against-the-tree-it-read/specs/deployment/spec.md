## ADDED Requirements

### Requirement: `deployment/FR-289` — the drift summary names the tree it checked

The drift summary SHALL record the commit of the tree it checked and the Lagrange ref of that tree's lock. The host status SHALL report a summary whose commit differs from the build tree's current commit as a pending check, a warning, whatever its findings.

#### Scenario: the summary names its tree {#deployment/FR-289/S1}
- **GIVEN** a git tree at commit C whose `mix.lock` pins Lagrange at ref R
- **WHEN** the summarizer writes the summary
- **THEN** the summary holds `tree: C` and `lagrange: R`

#### Scenario: a summary of an older tree {#deployment/FR-289/S2}
- **GIVEN** a summary with findings whose tree is C, and a build tree now at D
- **WHEN** the status runs
- **THEN** it prints a `warn drift` line naming C and D and does not fail on drift

### Requirement: `deployment/FR-290` — a build tree change starts the drift check

The drift role SHALL install a path unit that starts the drift service when the build tree's `.git/HEAD` changes.

#### Scenario: the path unit {#deployment/FR-290/S1}
- **GIVEN** the drift role's units
- **WHEN** they are rendered for a product
- **THEN** a `.path` unit watches `<tree>/.git/HEAD` and names the drift service as its unit
