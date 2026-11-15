## ADDED Requirements

### Requirement: `testing/FR-1259` - the shellcheck step takes a script by its shebang as well as its extension

The `shellcheck` step SHALL check a changed file that still exists when its name ends in `.sh`, or when it has no extension and its first line is a shebang naming `sh`, `bash`, `dash` or `ksh`, directly or through `env`. A whole run SHALL check every tracked file that matches the same rule. A file whose shebang names another interpreter SHALL NOT be checked.

#### Scenario: a changed extension-less script is planned {#testing/FR-1259/S1}
- **GIVEN** changed files `bin/tool` (first line `#!/usr/bin/env bash`), `bin/probe` (`#!/bin/sh -eu`), `bin/script` (`#!/usr/bin/env python3`) and `bin/none.py`
- **WHEN** the planner plans `shellcheck`
- **THEN** it runs on `bin/tool` and `bin/probe` only

#### Scenario: a whole run reads the tracked extension-less scripts {#testing/FR-1259/S2}
- **GIVEN** a repository tracking `scripts/run.sh`, `files/lane-gate` (a bash shebang), `files/tool` (a python shebang) and `files/notes.txt`
- **WHEN** the step runs with no file named
- **THEN** shellcheck is given `scripts/run.sh` and `files/lane-gate` and neither of the others

### Requirement: `testing/FR-1260` - the Ansible lint script prints lint output only

`ops/scripts/ansible-lint.sh` SHALL print nothing of the collection install it runs when the install succeeds, so that every line it prints is ansible-lint's. When the install fails the script SHALL print the install output and exit with status 2.

#### Scenario: a fresh install leaves no line behind {#testing/FR-1260/S1}
- **GIVEN** a tree with no installed collections and an install that prints `community.general:10.7.0 was installed successfully`
- **WHEN** the script runs
- **THEN** it exits 0 and its output holds ansible-lint's line and not the install line

#### Scenario: a failed install is shown {#testing/FR-1260/S2}
- **GIVEN** an install that fails with `ERROR: galaxy is down`
- **WHEN** the script runs
- **THEN** it exits 2 and its output holds that line

### Requirement: `testing/FR-1261` - a package test's temporary directory belongs to its run

A test under `packages/*/test` that tags `:tmp_dir` SHALL tag it as `tmp_dir: Gatehouse.Tests.TmpDir.run()`, so that runs of one suite side by side in a checkout keep apart. A bare `:tmp_dir` tag SHALL fail a test of the repository.

#### Scenario: no bare tag remains {#testing/FR-1261/S1}
- **GIVEN** the package tests of the repository
- **WHEN** an ops test reads every `@tag`, `@moduletag` and `@describetag` of `:tmp_dir`
- **THEN** none is bare, and one that is bare is reported with its file and line
