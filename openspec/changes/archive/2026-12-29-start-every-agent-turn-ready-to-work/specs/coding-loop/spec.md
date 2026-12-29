## ADDED Requirements

### Requirement: `coding-loop/FR-10149` - the runner's own mix children count as work

The watch SHALL count a VM whose argv runs `mix format`, `mix deps.get`,
`mix deps.compile`, `mix compile` or a gate task as work of the loop it runs
under, and SHALL NOT reap a silent loop while such a VM runs.

#### Scenario: a silent loop busy in its runner's mix child is left alone {#coding-loop/FR-10149/S1}
- **GIVEN** a live loop silent past its wait limit, with no agent process
- **WHEN** a VM under its unit runs `mix format`, `mix gatehouse.step`, `mix deps.get`, `mix deps.compile` or `mix compile`
- **THEN** the watch leaves the loop running and records no orphan

### Requirement: `coding-loop/FR-10150` - an answer's base merge brings deps to its lock

When an answered run merges its base into the slot, the runner SHALL bring
the slot's git deps to the merged `mix.lock` before the turn, as it does
before a first turn. A sync that cannot reach the lock SHALL hold the run on
`env:slot-deps` with no ask.

#### Scenario: the answer's turn sees deps at the merged lock {#coding-loop/FR-10150/S1}
- **GIVEN** a parked run whose slot holds a dep at `old`, and a base that raised the lock to `new`
- **WHEN** a person answers the run and the runner merges the base
- **THEN** the turn finds the dep at `new` and a `slot_deps_synced` event records the move to `new`

### Requirement: `coding-loop/FR-10151` - a turn as another account starts in a working build and host profile

The per-account build copy SHALL resolve each relative symbolic link to the
target the original link resolved to, and SHALL keep absolute links. A turn as
another account SHALL carry the loop's `LAGRANGE_LOOP_HOST` when the loop has
one, beside `GATEHOUSE_ACTOR=agent` and the platform's `safe.directory` trust.

#### Scenario: a relative link resolves in the copy {#coding-loop/FR-10151/S1}
- **GIVEN** a build tree with `lib/app/priv` linked relative to `apps/app/priv`, and an absolute link
- **WHEN** a turn as another account seeds its build root
- **THEN** the copy's relative link resolves to the same directory and the absolute link is unchanged

#### Scenario: the turn's env names the host profile and the actor {#coding-loop/FR-10151/S2}
- **GIVEN** a loop with a host profile path
- **WHEN** a turn runs as another account
- **THEN** its env holds `LAGRANGE_LOOP_HOST` with that path, `GATEHOUSE_ACTOR=agent` and `safe.directory` `*`

### Requirement: `coding-loop/FR-10152` - a turn that cannot start names its cause

An empty turn SHALL be classified by the cause its last error line names, from
a fixed set: sudo_refused, not_signed_in, git_ownership, disk_full, docker,
deps, build_lock, permission, missing_path, unknown, or no_error when there is
no error line. The cause SHALL appear in the harness fault, in the alert's key
`empty_turn:HOST:CAUSE` and reason, and in the run's ask.

#### Scenario: an empty turn opens an alert keyed by host and cause {#coding-loop/FR-10152/S1}
- **GIVEN** an agent that exits before its first message with a dependency error
- **WHEN** the turn ends empty twice
- **THEN** the harness fault and the alert carry cause `deps`, the alert key is `empty_turn:HOST:deps` and the run's ask names `cause deps`

#### Scenario: the cause follows the last error line {#coding-loop/FR-10152/S2}
- **GIVEN** the error lines of a refused sudo, a missing login, dubious ownership, a full disk, a missing docker socket, a dependency error, a build lock, a refused permission, a missing path, another error and none
- **WHEN** each is classified
- **THEN** each gets its cause from the fixed set
