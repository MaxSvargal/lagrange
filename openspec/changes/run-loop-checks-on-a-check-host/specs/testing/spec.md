## ADDED Requirements

### Requirement: `testing/FR-1418` - Gatehouse reads the host's seats file
`Gatehouse.HeavyRun.Remote.seats/1` SHALL add the seats the host seats file
(`GATEHOUSE_HEAVY_SEATS`, default `/etc/lagrange/heavy-seats.exs`) names for
the checkout's repository, by the basename of its main checkout (for a
linked worktree, the directory that holds its common `.git`), to the seats of
`.gatehouse.exs`; a seat named in both is taken from `.gatehouse.exs`. A
missing or unreadable file adds none. `GATEHOUSE_LOCAL_ONLY=1` still gives
none.

#### Scenario: a host file adds a check host {#testing/FR-1418/S1}
- **GIVEN** a checkout `lagrange` with the handback seat `dev1`, and a seats file naming `check` for `lagrange` and `other` for `resher`
- **WHEN** its seats are read
- **THEN** they are `dev1` and `check`

#### Scenario: a linked worktree takes its main checkout's seats {#testing/FR-1418/S2}
- **GIVEN** the seats file of S1 and a worktree `slot-3` whose `.git` file points into `lagrange/.git/worktrees/slot-3`
- **WHEN** its seats are read
- **THEN** they hold `check`

### Requirement: `testing/FR-1419` - a seat with no duration is estimated
When a remote seat answered and has no duration for the run's kind,
`Gatehouse.HeavyRun.Route.decide/4` SHALL take the local seat's duration
for it; with no duration anywhere the local seat wins as before.

#### Scenario: a busy local seat sends the run to a new seat {#testing/FR-1419/S1}
- **GIVEN** a local seat with a 600 s precommit and two precommits queued ahead, and a remote seat with none held and no durations
- **WHEN** a precommit is decided
- **THEN** it goes to the remote seat
