## ADDED Requirements

### Requirement: `verification/FR-1384` - a MODIFIED block is rebased on the living text by a 3-way merge before the archive

Before a change is archived, `mix gatehouse.openspec.rebase_deltas CHANGE` SHALL, for each MODIFIED requirement of the change's deltas, merge three texts: as base, the living requirement at the commit that last wrote the delta file, or at the delta file's first commit when the first lacks it; as theirs, the living requirement now; as ours, the delta's block. A clean merge SHALL replace the delta block with the result. A conflict, a requirement the living spec no longer holds, or one with no base SHALL refuse with exit 1, naming the change, the requirement id and the conflicting lines, and SHALL write nothing. The loop's archive and the lander's archive SHALL run it first and SHALL NOT archive a change it refused.

#### Scenario: an edit made by an earlier archive is kept {#verification/FR-1384/S1}
- **GIVEN** living `coding-loop/FR-246` with a sentence added by an archive after change x copied the requirement, and x's MODIFIED block that edits another sentence
- **WHEN** x is archived
- **THEN** the living requirement holds both the added sentence and x's edit

#### Scenario: the same line edited twice refuses {#verification/FR-1384/S2}
- **GIVEN** a living requirement whose first line changed after x copied it, and x's block that changes the same line differently
- **WHEN** `mix gatehouse.openspec.rebase_deltas x` runs
- **THEN** it exits 1 naming x, the requirement id and the line, and x's delta file is unchanged

#### Scenario: a requirement gone from the living spec refuses {#verification/FR-1384/S3}
- **GIVEN** x's MODIFIED block for a requirement another archive removed
- **WHEN** x is archived
- **THEN** the archive refuses naming the requirement as removed in the living spec, and x stays open
