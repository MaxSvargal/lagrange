## ADDED Requirements

### Requirement: `coding-loop/FR-10460` - A hold's bound has a database default

The loop store SHALL give `holds.until` the database default `now() + interval '7 days'`, so a writer on an older pin
that does not set `until` still places a hold; the resource SHALL keep `until` required.

#### Scenario: The holds bound carries a default {#coding-loop/FR-10460/S1}
- **GIVEN** the loop store migrations
- **WHEN** they are read in order
- **THEN** a migration gives `holds.until` a default

### Requirement: `coding-loop/FR-10462` - Shared store migrations keep older pins writing

A loop store migration whose forward body adds or modifies a column of an existing table to `null: false` without a
`default:` SHALL be refused, unless the same or a later migration gives that column a default, or the file carries
`# every pin writes: REASON` naming why every running pin already writes it.

#### Scenario: A NOT NULL without a default is refused {#coding-loop/FR-10462/S1}
- **GIVEN** a migration with `alter table(:holds) do modify(:until, :utc_datetime_usec, null: false) end` in `up/0`
- **WHEN** no migration gives `holds.until` a default and the file has no marker
- **THEN** the store's test fails naming the file, `holds` and `until`
