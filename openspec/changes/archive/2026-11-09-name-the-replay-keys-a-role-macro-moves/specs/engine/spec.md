## ADDED Requirements

### Requirement: `engine/FR-605` - a change to injected role code names the replay keys it moves

`mix precommit` SHALL fail an agent's diff, and report a person's, that
changes a `quote` inside a `defmacro` of a module under
`packages/lagrange_engine/lib` while `packages/lagrange_engine/CHANGELOG.md`
gains no line naming replay keys. Each finding SHALL name the file, the
module, and the line to add: "Replay keys move for roles that use X;
re-record with `mix fix --golden`". A change outside a `quote`, and one that
changes only formatting or comments inside it, SHALL pass.

#### Scenario: injected code changed {#engine/FR-605/S1}
- **GIVEN** a diff that changes a `quote` in a `__using__` of the engine and no CHANGELOG line naming replay keys
- **WHEN** `mix precommit` runs
- **THEN** it fails an agent and reports a person, naming the file, the module and the CHANGELOG line

#### Scenario: the CHANGELOG names it {#engine/FR-605/S2}
- **GIVEN** the same diff and an added CHANGELOG line naming replay keys
- **WHEN** the step runs
- **THEN** it reports nothing

#### Scenario: nothing injected changed {#engine/FR-605/S3}
- **GIVEN** a diff that changes a function outside any `quote`, or only the formatting or comments inside one
- **WHEN** the step runs
- **THEN** it reports nothing
