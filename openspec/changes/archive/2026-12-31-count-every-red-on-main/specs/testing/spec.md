## MODIFIED Requirements

### Requirement: `testing/FR-2080` - a test red twice on unrelated trees is quarantined

A suite run SHALL record each red test file with the tree and whether the
diff from the base reached its closure. When a red file's closure is not
reached and the record holds an unreached red of the same file on another
tree, the run SHALL quarantine the file with the two trees, their messages
and the tracked item `unrelated-red/<file>`, and SHALL take its lane's
verdict from its other files. A reached red SHALL fail whatever the file's
history. An empty diff SHALL count as reaching every file, so a run on the
base's own tree SHALL quarantine none and SHALL fail for each red file.
`mix gatehouse.quarantine` SHALL list each quarantined file.

#### Scenario: the second unrelated red quarantines the file {#testing/FR-2080/S1}
- **GIVEN** a file red on tree A, whose diff does not reach it
- **WHEN** it is red on tree B, whose diff does not reach it either
- **THEN** it is quarantined with its item and the trees A and B, and is not counted red

#### Scenario: a reached red still fails {#testing/FR-2080/S2}
- **GIVEN** a file with an earlier unrelated red
- **WHEN** it is red on a tree whose diff reaches its closure
- **THEN** it is counted red and not quarantined

#### Scenario: a first unrelated red is not quarantined {#testing/FR-2080/S3}
- **GIVEN** a file with no recorded red
- **WHEN** it is red on a tree whose diff does not reach it
- **THEN** it is counted red and its red is recorded for the next run

#### Scenario: a red on the base's own tree counts every time {#testing/FR-2080/S4}
- **GIVEN** a file quarantined by reds on two lanes
- **WHEN** it is red in two proofs of `main`, each at another commit of `main`
- **THEN** both proofs count it red
