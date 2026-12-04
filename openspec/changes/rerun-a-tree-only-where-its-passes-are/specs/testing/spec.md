## ADDED Requirements

### Requirement: `testing/FR-1521` - a product turns `--unpassed` on in `.gatehouse.exs`, and a selection the flag empties is a stated green

`tests: [unpassed: true]` in `.gatehouse.exs` SHALL make `mix gatehouse.affected`
with `--since` or `--since-base` select as it does with `--unpassed`
(`testing/FR-1532`); `--no-unpassed` SHALL turn it off for one run, and a value
other than a boolean SHALL be refused naming the key. With neither the setting
nor the flag every selection SHALL stay as it is. When `--unpassed` reduces a
selection of N files to none, the task SHALL exit 0, print `0 of N test files
selected: every file has a recorded pass on this tree`, start no test lane and
record no pass. A selection that is empty with no file dropped SHALL keep its
present output.

#### Scenario: the setting selects as the flag does {#testing/FR-1521/S1}
- **GIVEN** the checkout of `testing/FR-1532/S1` and `tests: [unpassed: true]`
- **WHEN** `mix gatehouse.affected --since-base --dry-run` runs on the same tree
- **THEN** it selects file B only, as `--since-base --unpassed` does

#### Scenario: no-unpassed restores the diff selection {#testing/FR-1521/S2}
- **GIVEN** the setting of S1
- **WHEN** `mix gatehouse.affected --since-base --no-unpassed --dry-run` runs
- **THEN** it selects files A and B

#### Scenario: every file passed {#testing/FR-1521/S3}
- **GIVEN** the checkout of S1 in which B has now passed too
- **WHEN** `mix gatehouse.affected --since-base --unpassed` runs
- **THEN** it exits 0 and prints `0 of 2 test files selected: every file has a recorded pass on this tree`, and no test lane starts

#### Scenario: an empty diff keeps its line {#testing/FR-1521/S4}
- **GIVEN** a checkout whose diff reaches no test, with no recorded pass
- **WHEN** `mix gatehouse.affected --since-base --unpassed` runs
- **THEN** it prints the no-selection line of `--since-base` and not the all-passed line
