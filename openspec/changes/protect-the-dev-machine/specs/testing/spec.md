## ADDED Requirements

### Requirement: `testing/FR-945` — a heavy run refuses a full Docker disk before its first step

A heavy run that uses Docker SHALL, once it holds the machine's turn and before its first step, read the Docker VM's free disk, and SHALL refuse to start below the floor, printing the free space, the floor and the command that shows what to clean. The floor SHALL default to 3 GB and SHALL be set by `.gatehouse.exs`. When Docker is not running, the run SHALL skip the check and print that it did.

#### Scenario: a full disk {#testing/FR-945/S1}
- **GIVEN** a Docker VM with 807 MB free and the default floor
- **WHEN** `mix prepush` takes its turn
- **THEN** it exits non-zero naming 807 MB, the 3 GB floor and `docker system df`, and no step has started

#### Scenario: enough disk {#testing/FR-945/S2}
- **GIVEN** a Docker VM with 5 GB free
- **WHEN** `mix prepush` takes its turn
- **THEN** its steps run

#### Scenario: no Docker {#testing/FR-945/S3}
- **GIVEN** Docker is not running
- **WHEN** a heavy run that uses Docker takes its turn
- **THEN** it prints that the disk check was skipped, and the run's own Docker steps report Docker's absence

#### Scenario: a configured floor {#testing/FR-945/S4}
- **GIVEN** `.gatehouse.exs` sets the floor to 10 GB and the VM has 5 GB free
- **WHEN** `mix prepush` takes its turn
- **THEN** it refuses naming the 10 GB floor

### Requirement: `testing/FR-946` — a Sobelow skip names the code it skips

The Sobelow step SHALL skip a finding only when a row of the project's skip table names its check, its file and the trimmed text of its flagged line, with a reason. The step SHALL fail a project whose `.sobelow-skips` is non-empty, naming the table that replaces it.

#### Scenario: lines inserted above {#testing/FR-946/S1}
- **GIVEN** a skipped `binary_to_term` finding
- **WHEN** ten lines are inserted above it
- **THEN** the step still passes

#### Scenario: the flagged line edited {#testing/FR-946/S2}
- **GIVEN** a skipped finding
- **WHEN** its flagged line is changed
- **THEN** the step fails naming the check, the file and the new line number

#### Scenario: another check on the same line {#testing/FR-946/S3}
- **GIVEN** a row skipping one check on a line
- **WHEN** a different check flags the same line
- **THEN** the step fails naming that check

#### Scenario: a row without a reason {#testing/FR-946/S4}
- **WHEN** a skip row has no reason
- **THEN** the step fails naming the row

#### Scenario: the old file {#testing/FR-946/S5}
- **GIVEN** a project with a non-empty `.sobelow-skips`
- **WHEN** the step runs
- **THEN** it fails naming `.sobelow-skips.tsv` and `mix gatehouse.sobelow.migrate`

### Requirement: `testing/FR-1008` — a host rehearsal takes the machine's turn

`mix host.rehearse` SHALL hold the machine's heavy-run lock for a fixture rehearsal, from before its release build until its report, when Gatehouse is loaded. A second heavy run SHALL wait and print the rehearsal's label, pid and directory, as for any other holder.

#### Scenario: a rehearsal while prepush runs {#testing/FR-1008/S1}
- **GIVEN** another process holds the heavy-run lock
- **WHEN** `mix host.rehearse demo` starts
- **THEN** it runs no build step until the lock frees, and prints the holder's label

#### Scenario: a prepush while a rehearsal runs {#testing/FR-1008/S2}
- **GIVEN** `mix host.rehearse demo` holds the lock
- **WHEN** `mix prepush` starts
- **THEN** it waits and prints `mix host.rehearse demo` as the holder


### Requirement: `testing/FR-1024` — a checkout's deps belong to it and match its lock

`mix precommit` SHALL fail before its first other step when the checkout's `deps` resolves to a directory outside the checkout, or when a dependency in it differs from the checkout's `mix.lock`, naming each such dependency and the command that fixes it. A worktree command SHALL create a linked worktree whose `deps` and `_build` are its own copy-on-write clones of the main checkout's, then fetch its own lock's dependencies into them, leaving the main checkout's `deps` unchanged.

#### Scenario: a shared deps directory {#testing/FR-1024/S1}
- **GIVEN** a worktree whose `deps` is a symlink to another checkout's `deps`
- **WHEN** `mix precommit` runs
- **THEN** it fails naming the link's target and the worktree command, and no other step has started

#### Scenario: a dependency behind the lock {#testing/FR-1024/S2}
- **GIVEN** a checkout's own `deps` holding ecto at a version other than its `mix.lock`'s
- **WHEN** `mix precommit` runs
- **THEN** it fails naming ecto, both versions and `mix deps.get`

#### Scenario: a new worktree {#testing/FR-1024/S3}
- **GIVEN** a branch whose `mix.lock` moves ash_sql past the main checkout's
- **WHEN** the worktree command creates a worktree on that branch
- **THEN** the worktree's `deps` holds the branch's ash_sql, and the main checkout's `deps` still holds its own
