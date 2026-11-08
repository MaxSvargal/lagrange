## ADDED Requirements

### Requirement: `verification/FR-1164` — a gate's verdict does not depend on which step loaded the product

A step that reads the configured product's definition SHALL get the same answer whether or not another step has already loaded the product module in the same VM.

#### Scenario: a product module nobody loaded yet {#verification/FR-1164/S1}
- **GIVEN** a VM with the product compiled on the code path and its module not yet loaded
- **WHEN** a step reads one option of the product's definition
- **THEN** it gets the option's value, not an error that the module is not a Spark DSL module

#### Scenario: a removed app's build directory {#verification/FR-1164/S2}
- **GIVEN** `_build/<env>/lib/` still holds the directory of an app the project no longer has, with an older module of the same name
- **WHEN** a source rule puts the build's ebin directories on the code path and loads a declaring module
- **THEN** only the project's own apps and dependencies are put on the path, and the stale module is not loaded

### Requirement: `verification/FR-1165` — a failed commit hook keeps the index

A commit whose hook fails SHALL leave the git index holding exactly what it held before the commit began.

#### Scenario: a precommit step fails {#verification/FR-1165/S1}
- **GIVEN** a staged change and a precommit step that fails
- **WHEN** `git commit` runs and the hook exits non-zero
- **THEN** `git diff --cached` lists the same files as before the commit

### Requirement: `verification/FR-1166` — a green push survives a moved main

A push to main whose prepush passed, and that the remote rejects because main moved, SHALL rebase onto the new main, rerun only the steps whose recorded pass does not cover the rebased tree, and push again. It SHALL stop after three attempts, or on a rebase conflict, and say which.

#### Scenario: main moved during prepush {#verification/FR-1166/S1}
- **GIVEN** a prepush that passed on tree A while another push moved main
- **WHEN** the push is rejected as non-fast-forward
- **THEN** the branch is rebased, the steps whose inputs changed rerun, and the push lands without a manual retry

#### Scenario: a conflicting rebase {#verification/FR-1166/S2}
- **GIVEN** the same rejection, and a rebase that conflicts
- **WHEN** the retry runs
- **THEN** it aborts the rebase, leaves the branch as it was, and names the conflicting files
