## RENAMED Requirements

- FROM: `### Requirement: `coding-loop/FR-523` - the load bound reads the load net of steal, and a host may set it`
- TO: `### Requirement: `coding-loop/FR-523` - the load is read net of steal, holds no turn, and a host may set the bound`

## ADDED Requirements

### Requirement: `coding-loop/FR-1922` - a new turn waits while this machine pages

Before it takes a turn slot, every loop turn (coder, reviewer and planner) SHALL ask `Lagrange.Loop.Room` whether this machine has room, and SHALL wait while a page was swapped out over one second and the memory pressure `some avg60` is at or over 5, or cannot be read. Pages swapped out under a lower pressure SHALL hold no turn: they are cold, and nothing stalls on memory. Neither the load nor the check seats SHALL hold a start: no `load_per_core` bound, no halving while a proof runs or a heavy run is aged, no check seat asked. While a turn waits, status SHALL show the hold `load:<turns dir>` with the swap growth, and the hold SHALL lift once the swap stops growing or the pressure falls under 5. Running turns SHALL NOT be stopped.

#### Scenario: swap growth stops starts, load does not {#coding-loop/FR-1922/S1}
- **GIVEN** 4 cores at load 5.0 with no swap growth, or load 1.0 with 12 pages swapped out in the second read and no pressure to read
- **WHEN** a turn asks to start
- **THEN** the first starts and status shows no load wait; the second waits, status says `waiting: 12 pages swapped out in 1 s`, and it starts once the swap stops growing

#### Scenario: the room asks no check seat and reads no load {#coding-loop/FR-1922/S2}
- **GIVEN** a machine at load 0.5 reading 2 pages swapped out and no memory pressure
- **WHEN** a turn asks the room
- **THEN** the room answers `waiting: 2 pages swapped out in 1 s`, naming neither the load nor a check seat

#### Scenario: cold pages swapped out hold no turn {#coding-loop/FR-1922/S3}
- **GIVEN** 1416 pages swapped out in the second read
- **WHEN** a turn asks the room at memory pressure 1.26, 4.99, 5.0 and 12.4, and once with none to read
- **THEN** it starts at 1.26 and 4.99, and waits at 5.0, at 12.4 and without a reading

### Requirement: `coding-loop/FR-1923` - the number of accounts never changes how many turns start

An account of the pool (`coding-loop/FR-240`) SHALL only be the sign-in a turn runs on: the turn SHALL take the signed-in, unheld account with the fewest running turns. No account SHALL cap its turns, and no count of accounts SHALL enter any limit; an account row of the host profile naming `turns:` SHALL load with the key ignored and a warning naming its row, and the `loop_host` role SHALL neither write such a key nor set a turn limit from the rows. A held, limited or signed-out account SHALL be skipped and SHALL NOT lower the number of turns that start. When no account may take the turn, the turn SHALL wait and say so once (`coding-loop/FR-013`).

#### Scenario: one account or two start alike {#coding-loop/FR-1923/S1}
- **GIVEN** a pool of one account and a pool of two on an idle machine, and a host profile whose row names `turns: 1`
- **WHEN** five turns ask to start on each pool, and then three more on each with the load at the cores
- **THEN** the profile naming `turns` loads with a warning naming its row, and the role renders rows without `turns`; five turns run on each pool, the two-account pool on both accounts; then none starts on either

#### Scenario: a held account is skipped and the count holds {#coding-loop/FR-1923/S2}
- **GIVEN** a pool of two accounts, the first held for quota
- **WHEN** four turns ask to start on an idle machine
- **THEN** all four run, each on the second account

## MODIFIED Requirements

### Requirement: `coding-loop/FR-523` - the load is read net of steal, holds no turn, and a host may set the bound

The machine's reading (`Lagrange.Loop.HostProfile.reading/0`) SHALL carry the
steal share: the share of CPU time in the steal column of `/proc/stat` since
the previous reading. A host without a steal column SHALL read steal 0. The
load SHALL hold no turn (`coding-loop/FR-1922`). `load_per_core` SHALL be one
of the keys a host profile may replace (`coding-loop/FR-140`); it bounds no
turn and stays the default of the gate's route floor (`coding-loop/FR-723`).

#### Scenario: stolen time does not hold a turn {#coding-loop/FR-523/S1}
- **GIVEN** 16 cores, load 30, steal 0.4 and one running turn
- **WHEN** the loop ticks
- **THEN** a turn starts and status shows no load wait; the steal read between two `/proc/stat` samples is the stolen share of the CPU time, and 0 without a steal column

#### Scenario: the host profile sets the bound {#coding-loop/FR-523/S2}
- **GIVEN** a repository with `load_per_core: 2.0` and a host profile with `load_per_core: 3.0`
- **WHEN** the loop reads its config on that host
- **THEN** the config holds `load_per_core` 3.0, from the profile
