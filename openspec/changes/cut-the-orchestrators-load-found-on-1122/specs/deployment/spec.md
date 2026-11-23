## ADDED Requirements

### Requirement: `deployment/FR-549` - a lane-gate prepush that waited proves its head on the current base

When `lagrange-lane-gate REPO prepush` admits a run, it SHALL merge the
repository's current `main` into the sent head in its seat clone and prove
the merge, as `deployment/FR-409` does for `lagrange-prepush`, recording both
the sent head and the base it proved in its verdict. A conflicting merge
SHALL end the run with exit 130 and `base conflict`, naming the paths, with
no step run. A run whose sent head already contains `main` SHALL prove it as
sent.

#### Scenario: main moved while the run waited {#deployment/FR-549/S1}
- **GIVEN** a queued lane-gate prepush for head H on base B, and `main` moved to M with no conflict while it waited
- **WHEN** the run is admitted
- **THEN** it proves the merge of H and M, and its verdict records H and M

#### Scenario: a conflict ends it at once {#deployment/FR-549/S2}
- **GIVEN** the same run where H conflicts with M
- **WHEN** it is admitted
- **THEN** it exits 130 with `base conflict` and the paths, and runs no step

### Requirement: `deployment/FR-547` - a delegate account drives the loop without its secrets

A loop host's `lagrange_loop_delegates` rows SHALL name Unix accounts that may
run the served loop commands of `coding-loop/FR-1499` as actor `delegate`
through the socket's group, and read the fleet's public key material, without
read access to the loop's environment file, its credentials or its database
password. A delegate SHALL be allowed `status`, `inbox`, `log`, `answer` and
`priority`, and refused every command a person gate holds, with a line naming
the command and the actor. The converge SHALL report a delegate that can read
a secret file of the loop as a failed check.

#### Scenario: a delegate sets a priority {#deployment/FR-547/S1}
- **GIVEN** a converged host with delegate row `dev2` and a running watch
- **WHEN** `dev2` runs the client's `priority CHANGE 4`
- **THEN** the priority is written by actor `delegate:dev2`, and `dev2` still cannot read the loop's environment file

#### Scenario: a person-gated command is refused {#deployment/FR-547/S2}
- **GIVEN** the same host
- **WHEN** `dev2` runs `approve CHANGE`
- **THEN** it is refused naming `approve` and actor `delegate`, and nothing is written

### Requirement: `deployment/FR-548` - agent worktrees start from a warm clone per host

A loop host SHALL keep one warm clone per repository with `deps/` and
`_build` at the mirror's `main` lock, refreshed after each landing from the
warm seed of `start-loop-worktrees-from-a-warm-build`.
`mix gatehouse.lane.new` SHALL, on a host that has the warm clone, add the
lane's worktree off it and copy its built `deps/` and `_build` before the
first compile, instead of cloning the repository. It SHALL print which warm
clone it used, and fall back to today's path when none exists.

#### Scenario: a new lane compiles incrementally {#deployment/FR-548/S1}
- **GIVEN** a host with a warm clone at the current lock
- **WHEN** an agent runs `mix gatehouse.lane.new NAME`
- **THEN** no clone is made, the worktree's first `mix compile` compiles only files changed since the warm clone's head, and the command printed the warm clone's path

#### Scenario: no warm clone, today's path {#deployment/FR-548/S2}
- **GIVEN** a host with no warm clone
- **WHEN** the same command runs
- **THEN** it says so and creates the lane as today
