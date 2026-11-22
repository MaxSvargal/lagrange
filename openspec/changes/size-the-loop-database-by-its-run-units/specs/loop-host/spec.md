## MODIFIED Requirements

### Requirement: `deployment/FR-376` - a loop host whose connections do not fit its cluster is refused

Before any command runs, a loop host's declaration SHALL be refused
when its loop cluster's connection budget exceeds the cluster's
`max_connections` less its reserve. The budget SHALL be the loop
database's limit (`deployment/FR-377`), plus the heavy runs times
what one gate needs free, plus each staging's `POOL_SIZE`, ten where
the staging sets none. The refusal SHALL name every figure, the run
units and the answer units apart, and the variable that raises the
cluster's share. Each figure SHALL be the inventory's variable, else
the role's default.

#### Scenario: the dev server's rows {#deployment/FR-376/S1}
- **GIVEN** two accounts of 16 turns, two watching repositories with no `answers`, three heavy runs, a staging of pool 5 and `lagrange_loop_db_max_connections: 400`
- **WHEN** the declaration loads with a run pool of 2, and again with a run pool of 10
- **THEN** the first loads with the loop database at 104, and the second is refused with budget 477 over 380, naming the loop database's 424 as 40 units (32 turns, 8 answers) x 10, 2 watches x 4 and 16 for commands, 3 heavy runs x 16, staging 5, max_connections 400 and reserve 20

#### Scenario: the role's defaults {#deployment/FR-376/S2}
- **GIVEN** rows that name no connection figure, and the dev server's rows on the default cluster of 200
- **WHEN** each declaration loads, and the dev server's again with 32 turns per account
- **THEN** both load, and the third is refused naming `lagrange_loop_db_max_connections`

#### Scenario: a staging without a pool size {#deployment/FR-376/S3}
- **GIVEN** one account of 4 turns, a staging with no `POOL_SIZE` and one with `POOL_SIZE` 3
- **WHEN** the budget is counted
- **THEN** the stagings count 13 and the loop database 24

### Requirement: `deployment/FR-377` - the loop database is held to the loop's connections

The databases role SHALL give the loop owner's database a
`CONNECTION LIMIT` of its run units plus its answer units, times a
run's pool, plus each watching repository with a checkout times a
watch's pool, plus the one-off commands' share, the same figure the
budget counts (`deployment/FR-376`). The run units SHALL be the sum of
the accounts' turns. The answer units SHALL be, for each watching
repository with a checkout, the owner row's `answers`, else
`lagrange_loop_db_answer_units`. It SHALL give the loop owner's role an
`idle_session_timeout`. The cluster's other databases, which the gates
use, keep the rest.

#### Scenario: the limit the budget counts {#deployment/FR-377/S1}
- **GIVEN** the dev server's rows: two accounts of 16 turns, two watching repositories, a watching row without a checkout and a row without watch
- **WHEN** the databases role converges the loop owner, and again with the owner row's `answers: 6`
- **THEN** `lagrange_loop_dev1` gets connection limit 104, then 112, each the budget's figure for the same rows, the owner role gets `idle_session_timeout` `15min`, and rows that declare nothing give 48
