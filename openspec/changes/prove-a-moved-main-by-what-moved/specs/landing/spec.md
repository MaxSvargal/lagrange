## MODIFIED Requirements

### Requirement: `landing/FR-009` - a batch of lane branches lands through one command

`mix gatehouse.hotfix.land BRANCH...` SHALL merge each named branch onto the remote's `main` in a clean clone, one batch at a time per repository, and SHALL skip a branch that conflicts, naming it and its files, while the others land. Before its one fast-forward push it SHALL rewrite the changed `merge=regenerate` files, commit the formatted files, compile with warnings as errors and run the static and OpenSpec checks; a red SHALL stop the push and name its step. When `main` moved it SHALL merge it and prove the result again, at most three times in all. It SHALL run no proof again when the merged tree is the tree it proved, and SHALL leave out format, Ash sections and static when the commits `main` gained change no file of the batch and no file at the root of the repository. The command of `land: [prove:]` SHALL be queued after the push and not waited on.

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

#### Scenario: main moves in other files {#landing/FR-009/S4}
- **GIVEN** a proved batch, and a `main` that gained a commit of another directory's file
- **WHEN** the landing merges it
- **THEN** it compiles and runs the guards again, runs static no second time, and pushes both

#### Scenario: main moves to the tree already proved {#landing/FR-009/S5}
- **GIVEN** a proved batch, and a `main` that gained a commit without a change of a file
- **WHEN** the landing merges it
- **THEN** it runs no proof a second time and pushes
