## ADDED Requirements

### Requirement: `testing/FR-1444` - Gatehouse reads the user's seats file

When `GATEHOUSE_HEAVY_SEATS` is unset and `/etc/lagrange/heavy-seats.exs` does not exist, `Gatehouse.HeavyRun.Remote.seats/1` SHALL read the seats file `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs`, else `~/.config/lagrange/heavy-seats.exs`, as it reads the host's file (`testing/FR-1437`). `GATEHOUSE_LOCAL_ONLY=1` still gives none.

#### Scenario: a workstation without a host file takes the user's seats {#testing/FR-1444/S1}
- **GIVEN** a checkout `lagrange` with the handback seat `dev1`, no `GATEHOUSE_HEAVY_SEATS`, no host file, and a user seats file naming `check` for `lagrange`
- **WHEN** its seats are read
- **THEN** they are `dev1` and `check`

### Requirement: `testing/FR-1445` - a tie between remote seats goes to the most free cores

When remote seats have the same lowest expected finish, `Gatehouse.HeavyRun.Route.decide/4` SHALL take the one whose report's `cpus` minus `load` is greatest; a seat with no `cpus` or `load` counts as none free. The local seat SHALL still win a tie with any remote seat.

#### Scenario: an idle check host beats a busy loop host listed first {#testing/FR-1445/S1}
- **GIVEN** a local seat with two precommits held, a remote `dev1` with 16 CPUs at load 12 and a remote `check` with 32 CPUs at load 1, both with no runs held and the same precommit duration, `dev1` listed first
- **WHEN** a precommit is decided
- **THEN** it goes to `check`
