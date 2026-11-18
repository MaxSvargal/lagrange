## ADDED Requirements

### Requirement: `coding-loop/FR-522` - the repositories of one loop database share its limit

When the loops of several repositories share one loop database, the watch of
a repository with a startable change SHALL NOT wait on the machine's limit
(`coding-loop/FR-012`) while that repository runs fewer loops than its share,
the limit divided by the number of repositories with a running loop or a
startable change, rounded down and at least 1. A repository at or over its
share SHALL start nothing while another repository is under its share and
waits; otherwise a free slot SHALL go to the first watch that asks. The wait
line SHALL name the share and the loops each repository holds. No running loop
SHALL be stopped.

#### Scenario: a starved repository takes the next slot {#coding-loop/FR-522/S1}
- **GIVEN** a limit of 8, repository A running 8 loops with more startable, and repository B with one startable change and none running
- **WHEN** a loop of A ends and both watches tick
- **THEN** B starts its change and A starts nothing

#### Scenario: an idle repository leaves its share to the other {#coding-loop/FR-522/S2}
- **GIVEN** a limit of 8, repository A with 10 startable changes, and repository B with none running and none startable
- **WHEN** A's watch ticks
- **THEN** A starts 8 loops

#### Scenario: the wait names the share {#coding-loop/FR-522/S3}
- **GIVEN** the state of S1 before a loop of A ends
- **WHEN** B's watch ticks
- **THEN** B's wait line reads that its share is 4 of 8 and A holds 8

### Requirement: `coding-loop/FR-523` - the load bound reads the load net of steal, and a host may set it

The load that `coding-loop/FR-412` compares with its bound SHALL be the
one-minute load times the share of CPU time not in the steal column of
`/proc/stat` since the previous reading. A host without a steal column SHALL
read steal 0. `load_per_core` SHALL be one of the keys a host profile may
replace (`coding-loop/FR-140`).

#### Scenario: stolen time does not hold a turn {#coding-loop/FR-523/S1}
- **GIVEN** 16 cores, load 30, steal 0.4, `load_per_core` 1.0 and one running turn
- **WHEN** the loop ticks
- **THEN** the load read is 18, over the bound of 16, and status says `waiting: load 18 over 16`; with steal 0.5 the load read is 15 and a turn starts

#### Scenario: the host profile sets the bound {#coding-loop/FR-523/S2}
- **GIVEN** a repository with `load_per_core: 2.0` and a host profile with `load_per_core: 3.0`
- **WHEN** the loop reads its config on that host
- **THEN** the bound is 3.0 times the cores
