## ADDED Requirements

Reason (`verification/FR-1090`): a product's rule, its permitted files and the count that bounds them live in three places that nothing ties together.

### Requirement: `verification/FR-1255` — a catalogue row names a gate that exists

When `.gatehouse.exs` sets `standards:`, the `source_rules` step SHALL read the catalogue and SHALL report, naming the row, each row with no `code`, no `gate`, no `ceiling` or no `doc` anchor, each repeated `code`, and each `gate` that does not resolve to a source rule, a loadable verifier module, an existing test file or a listed step. Without `standards:` it SHALL read nothing.

#### Scenario: a row whose rule was deleted {#verification/FR-1255/S1}
- **GIVEN** a catalogue row whose gate is `{:source_rule, "hand_workers"}` and no rule module names `hand_workers`
- **WHEN** the `source_rules` step runs
- **THEN** it fails naming the row's code and the missing rule

#### Scenario: a repeated code and a missing anchor {#verification/FR-1255/S2}
- **GIVEN** two rows with one code and a third row with no `doc`
- **WHEN** the `source_rules` step runs
- **THEN** it reports the repeated code once and the third row by its code

### Requirement: `verification/FR-1256` — a standard's seams are counted by a ratcheted row

Each catalogue row SHALL have a keyed row in the standards ceilings file, keyed by its code. The step SHALL fail when the row's seam list is longer than that row. `--write` SHALL only lower it.

#### Scenario: a seam is added past the ceiling {#verification/FR-1256/S1}
- **GIVEN** a standard whose ceiling row is 3 and a seams file that lists 4 files for its rule
- **WHEN** the `source_rules` step runs
- **THEN** it fails naming the code, 4 and 3

#### Scenario: writing lowers and never raises {#verification/FR-1256/S2}
- **GIVEN** a ceiling row of 3 and a seam list of 2, then a ceiling row of 2 and a seam list of 3
- **WHEN** `--write` runs for each
- **THEN** the first row becomes 2 and the second stays 2 and the step still fails

### Requirement: `verification/FR-1257` — a finding names its standard

A finding of a rule that a catalogue row names SHALL print the row's code and doc anchor beside the rule name.

#### Scenario: a catalogued rule hit {#verification/FR-1257/S1}
- **GIVEN** a rule hit on a file outside the seams, and a catalogue row for that rule with code `ST-09` and a doc anchor
- **WHEN** the `source_rules` step runs
- **THEN** the finding line holds `ST-09` and the anchor

#### Scenario: an uncatalogued rule hit {#verification/FR-1257/S2}
- **GIVEN** a rule hit for a rule no row names
- **WHEN** the `source_rules` step runs
- **THEN** the finding line is the one the step prints today
