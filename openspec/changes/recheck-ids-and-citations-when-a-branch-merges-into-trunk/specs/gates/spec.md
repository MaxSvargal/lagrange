## ADDED Requirements

### Requirement: `gates/FR-084` - a merge into trunk is refused when it brings an id collision or a broken citation

The git hooks of gatehouse SHALL include `pre-merge-commit`. On a merge into the project's base branch it SHALL run the id collision check, the `unreserved ids` check and the `citations` check over the changes the merge adds to the index, and SHALL refuse the merge with each finding and the fix of its check. It SHALL run no other check, and after 60 seconds it SHALL print the command that runs them and SHALL let the merge through.

#### Scenario: a collision refuses the merge {#gates/FR-084/S1}
- **GIVEN** a repository with the hooks installed, a base that holds `a/FR-001`, and a branch whose draft declares `a/FR-001` for another requirement
- **WHEN** `git merge` of the branch into the base runs
- **THEN** it exits non-zero, names the id and `mix gatehouse.openspec.renumber`, and the base does not move

#### Scenario: a clean merge goes through {#gates/FR-084/S2}
- **GIVEN** a branch with no collision and no broken citation
- **WHEN** the merge runs
- **THEN** it exits 0 and the base moves
