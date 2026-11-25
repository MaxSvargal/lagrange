## ADDED Requirements

### Requirement: `coding-loop/FR-770` - a routed run whose commit the seat holds is sent without a bundle

When a routed gate run's commit is an ancestor of, or equal to, the newest base the seat's mirror holds, the client SHALL NOT refuse the run for an empty bundle. It SHALL send the commit's name instead of a bundle, and the lane gate SHALL check that commit out after its usual fetch and run the gate on it.

#### Scenario: a tree equal to its base runs on the seat {#coding-loop/FR-770/S1}
- **GIVEN** a seat mirror whose `main` is commit C and a worktree whose HEAD and tree are C
- **WHEN** the run is routed to that seat
- **THEN** the seat runs the gate on C and the log holds no "Refusing to create empty bundle" and no "refused the run"

#### Scenario: a commit the seat lacks still goes as a bundle {#coding-loop/FR-770/S2}
- **GIVEN** the mirror of S1 and a worktree with one commit D on top of C
- **WHEN** the run is routed
- **THEN** the client sends a bundle holding D over C, as today

### Requirement: `coding-loop/FR-771` - a seat report runs on code no older than the remote's main

When the lane gate answers `heavy seat` and its first clone is held by no run, it SHALL first move that clone to the remote's `main`, at most once per five minutes, and fetch dependencies only when `mix.lock` moved. A clone that cannot move SHALL answer with the fields of `heavy status`, not with an error.

#### Scenario: an old first clone still answers {#coding-loop/FR-771/S1}
- **GIVEN** a first clone checked out at a commit that has no `seat` subcommand, and a remote `main` that has it
- **WHEN** a client asks `lagrange-lane-gate REPO heavy seat --json`
- **THEN** the answer is one JSON report with a `seat` field and exit status 0

#### Scenario: a held clone is not moved {#coding-loop/FR-771/S2}
- **GIVEN** the clone of S1 held by a running gate
- **WHEN** a client asks for the report
- **THEN** the clone's HEAD is unchanged and the answer holds the `heavy status` fields

### Requirement: `coding-loop/FR-772` - a seat's estimate is its own or is named as borrowed

A seat SHALL record and read its precommit runs under one kind, whether they ran as `mix precommit` or as `mix gatehouse.step precommit`. When a seat has no figure of its own and the route uses the asking host's figure for it, the route line SHALL print `(borrowed)` after that figure, and a tie against a borrowed figure SHALL go to the seat with the lower load per core.

#### Scenario: the check host's own precommit rows are read {#coding-loop/FR-772/S1}
- **GIVEN** a remote seat whose history holds five green `step:precommit` rows of 400 s and a local history whose median is 3,560 s
- **WHEN** the route decides a `mix precommit`
- **THEN** the remote seat's figure is 400 s and the route line does not say `(borrowed)`

#### Scenario: a borrowed tie goes to the lighter seat {#coding-loop/FR-772/S2}
- **GIVEN** a remote seat with no precommit rows at load 0.4 per core and a local seat under its ceiling at load 1.2 per core
- **WHEN** the route decides a `mix precommit`
- **THEN** the remote seat wins and its figure is printed with `(borrowed)`

### Requirement: `coding-loop/FR-773` - the asking host is not its own remote seat

A configured remote seat whose host is this machine and whose user is the current user SHALL NOT be asked over SSH; the route SHALL count it as the local seat only.

#### Scenario: the hand-back row on its own host {#coding-loop/FR-773/S1}
- **GIVEN** a hand-back row `dev1@HOST` read by a process running as `dev1` on HOST
- **WHEN** the route lists its seats
- **THEN** no SSH command is started for that row and the route line names no `dev1@HOST` seat
