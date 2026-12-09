## ADDED Requirements

### Requirement: `verification/FR-9157` - an instruct commit touches only what it commits

`mix gatehouse.instruct` SHALL leave untracked files, unstaged edits and ignored files of the worktree byte-identical, on a commit and on a refusal. It SHALL run no checkout, reset or clean of the worktree.

#### Scenario: untracked and unstaged work survives {#verification/FR-9157/S1}
- **GIVEN** a staged test edit, an untracked file `new.ex` and an unstaged edit to another tracked file
- **WHEN** a listed person runs `mix gatehouse.instruct` covering the staged path
- **THEN** HEAD is one new commit holding only the staged edit, and `new.ex` and the unstaged edit read as before

#### Scenario: a refusal changes no file {#verification/FR-9157/S2}
- **GIVEN** the same worktree and `GATEHOUSE_ACTOR=agent`
- **WHEN** the task runs
- **THEN** it exits non-zero, HEAD does not move and every file reads as before

### Requirement: `verification/FR-9158` - an instruction covers its file for the rest of the lane

`test_integrity` SHALL judge a test file that an instruction commit between the lane base and HEAD covers (`Gatehouse.Base.instruction/3`) against that commit's version of the file. A later commit of the lane that does not change the file again SHALL raise no finding for it.

#### Scenario: a second change's commit passes {#verification/FR-9158/S1}
- **GIVEN** a lane whose first change moved tests in `a_test.exs` under an instruction covering `a_test.exs`, and a second change's task commit that does not touch `a_test.exs`
- **WHEN** `test_integrity` runs on that commit
- **THEN** it raises no finding for `a_test.exs`

#### Scenario: a later edit is judged again {#verification/FR-9158/S2}
- **GIVEN** the same lane and a second commit that removes another test from `a_test.exs`
- **WHEN** `test_integrity` runs
- **THEN** it reports the removal and names the instruction
