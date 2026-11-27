## ADDED Requirements

### Requirement: `testing/FR-1532` - `--unpassed` drops recorded passes from a diff selection

`mix gatehouse.affected --unpassed` SHALL, together with `--since REF` or
`--since-base`, select only the files of that selection whose current key
has neither a recorded pass nor a recorded whole-file skip in the pass store.
When `--since-base` finds no fork, it SHALL reduce the every-test selection
the same way. Alone, `--unpassed` SHALL select what the task selects with no
flag. The count line SHALL name how many selected files the flag dropped,
and `--explain` SHALL print each dropped file with `recorded pass` or
`recorded skip`. Without `--unpassed` every selection SHALL stay as it is.

#### Scenario: a rerun on the same tree selects only the failed file {#testing/FR-1532/S1}
- **GIVEN** a git checkout on a branch whose commit changes a file that tests A and B reach, and a run of `mix gatehouse.affected --since-base` in which A passed and B failed
- **WHEN** `mix gatehouse.affected --since-base --unpassed --dry-run` runs on the same tree
- **THEN** it selects B only and the count line says one file had a recorded pass

#### Scenario: no fork still subtracts the passes {#testing/FR-1532/S2}
- **GIVEN** a checkout whose base ref does not exist and a recorded pass for test A of three test files
- **WHEN** `mix gatehouse.affected --since-base --unpassed --dry-run` runs
- **THEN** it prints the `no fork` line and selects the other two files

#### Scenario: explain names the dropped files and the flag alone changes nothing {#testing/FR-1532/S3}
- **GIVEN** the checkout of S1 after its first run
- **WHEN** `--since-base --unpassed --explain --dry-run` runs, and then `--unpassed --dry-run` and the task with no flag run
- **THEN** the first prints `A: recorded pass`, and the last two select the same files
