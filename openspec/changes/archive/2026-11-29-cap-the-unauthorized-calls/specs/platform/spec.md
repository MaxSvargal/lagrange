## ADDED Requirements

### Requirement: `platform/FR-341` - a package's unauthorized calls only fall

The gates SHALL count, per package, the calls in `lib` that turn
authorization off, by parsed source, and SHALL fail a package whose count
is above its row in `ops/baselines/unauthorized_calls.ceiling`. A package
with no row is held at zero. A row SHALL only fall.

#### Scenario: a new unauthorized call fails {#platform/FR-341/S1}
- **WHEN** a package at its row gains `authorize?: false`
- **THEN** the check names the package, its row and the new line

#### Scenario: text that says the words does not count {#platform/FR-341/S2}
- **WHEN** a moduledoc or a comment says `authorize?: false`
- **THEN** the count does not change
