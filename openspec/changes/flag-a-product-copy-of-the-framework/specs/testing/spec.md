## ADDED Requirements

### Requirement: `testing/FR-1204` — a product copy of a framework file or module is flagged

A product's gate SHALL fail when a file in the product has the same path as a file the framework ships, defines a module the framework defines, or matches a framework file's normalized content at or above the configured share, unless the product records a reason for that path. The failure SHALL name the product file, the framework file and which of the three matched.

#### Scenario: same module name, different content {#testing/FR-1204/S1}
- **GIVEN** a product file outside `ops/` defining a module the framework dependency also defines, with different content
- **WHEN** precommit runs
- **THEN** the gate fails naming both files and "module"

#### Scenario: near-identical content under another name {#testing/FR-1204/S2}
- **GIVEN** a product module whose normalized lines match a framework file at 0.9, with the share set to 0.8
- **WHEN** precommit runs
- **THEN** the gate fails naming both files and "content"; with the product's path in `allow:` and a reason, it passes and the report lists the reason
