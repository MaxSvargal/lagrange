## ADDED Requirements

### Requirement: `landing/FR-009` - a batch of lane branches lands through one command

`mix gatehouse.hotfix.land BRANCH...` SHALL merge each named branch onto the remote's `main` in a clean clone, one batch at a time per repository, and SHALL skip a branch that conflicts, naming it and its files, while the others land. Before its one fast-forward push it SHALL rewrite the changed `merge=regenerate` files, commit the formatted files, compile with warnings as errors and run the static and OpenSpec checks; a red SHALL stop the push and name its step. When `main` moved it SHALL merge it and prove the result again, at most three times in all. The command of `land: [prove:]` SHALL be queued after the push and not waited on.

#### Scenario: two of three branches land {#landing/FR-009/S1}
- **GIVEN** three branches, the second in conflict with the first, the third with an unformatted file, and two that changed one generated file
- **WHEN** the batch lands
- **THEN** `main` holds the first and the third, formatted, with the generated file fresh, the second is named with its file, and the heavy check is queued for the landed commit

#### Scenario: main moves during the proof {#landing/FR-009/S2}
- **GIVEN** a batch whose compile runs while another commit reaches `main`
- **WHEN** the landing reads `main` again
- **THEN** it merges that commit, compiles again and pushes both

#### Scenario: nothing reaches main on a red {#landing/FR-009/S3}
- **GIVEN** a batch with a red compile, one with an unknown branch, and one started while another holds the repository
- **WHEN** each runs
- **THEN** `main` stays as it was, each names its cause, and no heavy check is queued
