## ADDED Requirements

### Requirement: `testing/FR-299` — complexity is ratcheted per package

The gate SHALL measure, per package, modules over 400 lines, functions over
40 lines, moduledocs over 15 lines, application config keys read,
environment variables read, and behaviours with one implementation and no
test double, and SHALL report each measure above its committed ceiling,
naming the files. Writing the ceiling SHALL only lower it.

#### Scenario: a module grows past the ceiling {#testing/FR-299/S1}
- **WHEN** a commit makes one more module exceed 400 lines than the ceiling allows
- **THEN** the step reports the measure and names the module

#### Scenario: writing never raises {#testing/FR-299/S2}
- **WHEN** `--write` runs while a measure is above its row
- **THEN** the row keeps its value
