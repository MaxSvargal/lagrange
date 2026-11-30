## ADDED Requirements

### Requirement: `coding-loop/FR-970` - each queued landing is pre-gated at queue time

When an entry is queued in the land queue, the lander SHALL run its pre-gate: a merge check of the entry onto the base head and onto each earlier queued entry, then one lane gate precommit of the entry on a check-host seat (the cheap list of `gates/FR-094`) and the entry's rehearsal set. It SHALL write the result on the entry as `ok`, `conflict` with the other side and the files, or `red` with the step. A base move past the checked head SHALL rerun it once.

#### Scenario: a conflict is named at queue time {#coding-loop/FR-970/S1}
- **GIVEN** a queued entry A and a new entry B that both change one line of `config.ex`
- **WHEN** B is queued
- **THEN** B's pre-gate is `conflict` naming A and `config.ex`, before any train forms

#### Scenario: a red cheap stage is named at queue time {#coding-loop/FR-970/S2}
- **GIVEN** an entry whose tree fails a step of the `cheap:` list
- **WHEN** it is queued and a seat is free
- **THEN** its pre-gate is `red` naming that step

### Requirement: `coding-loop/FR-971` - a busy host delays a pre-gate and never fails it

When the seat's run ends in exit 75 or the verdict `overload` (`testing/FR-1571`, `testing/FR-1572`), the pre-gate SHALL try again later and SHALL leave the entry `pending`. A train SHALL form from `ok` entries first and SHALL take a `conflict` or `red` entry only alone.

#### Scenario: a busy seat leaves the entry pending {#coding-loop/FR-971/S1}
- **GIVEN** a queued entry and a seat that answers exit 75
- **WHEN** the pre-gate runs
- **THEN** the entry stays `pending` and is tried again, never `red`

#### Scenario: a train forms from ok entries first {#coding-loop/FR-971/S2}
- **GIVEN** entries A `ok`, B `conflict` and C `ok`, queued in that order
- **WHEN** a train forms with room for two
- **THEN** it holds A and C
