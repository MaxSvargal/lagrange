## ADDED Requirements

### Requirement: `coding-loop/FR-1573` - a superseding entry carries the approvals of the entries it supersedes

When `enqueue` supersedes an entry (`coding-loop/FR-953`), the new entry's `approve` names SHALL be its own names followed by the names of each superseded entry not yet in the list, in first-seen order, less every name whose change the base's `main` already carries as approved. The supersede record SHALL name the carried names. With `--no-carry` the entry SHALL keep only its own names and the record SHALL name the names dropped.

#### Scenario: the names move to the new entry {#coding-loop/FR-1573/S1}
- **GIVEN** a queued entry for `lane/a` with approve `x y z` and a branch `lane/a2` descending from it, queued with approve `w`
- **WHEN** `lane/a2` is queued
- **THEN** its entry holds approve `w x y z` and the supersede record names `x y z` as carried

#### Scenario: an approved change is not carried {#coding-loop/FR-1573/S2}
- **GIVEN** the superseded entry names `x y` and `main` already carries `y` as approved
- **WHEN** the superseding entry is queued
- **THEN** its approve holds `x` only

#### Scenario: no carry is explicit {#coding-loop/FR-1573/S3}
- **GIVEN** the superseded entry names `x y`
- **WHEN** the new entry is queued with `--no-carry`
- **THEN** its approve is empty and the supersede record names `x y` as dropped
