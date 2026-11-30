## ADDED Requirements

### Requirement: `gates/FR-082` - one command runs every cheap check of a lane's merge with the base

`mix gatehouse.handback --cheap` SHALL merge the base into the hand-back's throwaway worktree of the lane's head, run each check of the product's `cheap:` list there, every one to its end, on no heavy seat, and record a `handback-cheap` verdict of the merged tree naming the base it merged. It SHALL print one line per failed check with its first finding and the fix its step declares, and SHALL exit non-zero when a check failed or the merge conflicts, then naming the conflicting paths. It SHALL start no suite, no canary and no seed repeat.

#### Scenario: every red is printed with its fix {#gates/FR-082/S1}
- **GIVEN** a lane whose merge fails a `docs.rules` fixture check and a `format` fixture check, each with a fix text
- **WHEN** `mix gatehouse.handback --cheap` runs
- **THEN** it exits non-zero, both checks ran, and the output holds the first finding and the fix text of each

#### Scenario: a check of another lane's landing is seen {#gates/FR-082/S2}
- **GIVEN** a lane green alone, and a base that moved and holds a file the lane's merge leaves missing for a check
- **WHEN** it runs
- **THEN** the check's finding is printed for the merge, and the verdict row names the base that was merged

#### Scenario: no heavy run starts {#gates/FR-082/S3}
- **GIVEN** a `cheap:` list of two checks and a step runner that records the suites and heavy commands it is asked to start
- **WHEN** it runs green
- **THEN** it started none, and a `handback-cheap` verdict with status `ok` names the merged tree

### Requirement: `gates/FR-083` - a lane is pushed only after its cheap checks passed on a merge with the current base

`mix gatehouse.lane.push` SHALL refuse a HEAD for which the verdict record holds no `ok` `handback-cheap` row on a merge of HEAD with the base's current tip, and the refusal SHALL print `mix gatehouse.handback --cheap`. The base SHALL be the remote base, fetched before the check; when the fetch fails, the push SHALL refuse.

#### Scenario: no verdict, no push {#gates/FR-083/S1}
- **GIVEN** a clean lane with a green `precommit` verdict and no `handback-cheap` verdict
- **WHEN** `mix gatehouse.lane.push` runs
- **THEN** it pushes nothing and its refusal prints `mix gatehouse.handback --cheap`

#### Scenario: a moved base makes the verdict stale {#gates/FR-083/S2}
- **GIVEN** a lane with a green verdict on a merge with base commit A, and the base at B
- **WHEN** the push runs
- **THEN** it pushes nothing and names A and B

#### Scenario: a green lane is pushed {#gates/FR-083/S3}
- **GIVEN** a lane with a green verdict on a merge with the base's current tip
- **WHEN** the push runs
- **THEN** the branch holds HEAD
