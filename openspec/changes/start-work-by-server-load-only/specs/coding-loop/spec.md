## ADDED Requirements

### Requirement: `coding-loop/FR-1922` - a new turn starts only while the servers have room

Before it takes a turn slot, every loop turn (coder, reviewer and planner) SHALL ask whether the servers have room, and SHALL start only while both hold: the check seats the checkout names (`testing/FR-1347`) are together under 90% busy, their five-minute load over their CPUs from each seat's report; and this machine is not overloaded, its one-minute load net of steal (`coding-loop/FR-523`) under its cores and no page swapped out over one second. Nothing else SHALL hold a start by load: no `load_per_core` bound, no halving while a proof runs or a heavy run is aged, no exception for a machine with no turn running. A seat that does not answer SHALL hold nothing. While a turn waits, status SHALL show the hold `load:<turns dir>` with what has no room, and the hold SHALL lift once there is room. Running turns SHALL NOT be stopped.

#### Scenario: an overloaded machine stops starts {#coding-loop/FR-1922/S1}
- **GIVEN** 4 cores, load 5.0 and no turn running, or load 1.0 with 12 pages swapped out in the second read
- **WHEN** a turn asks to start
- **THEN** it waits and status says `waiting: load 5 over 4 cores` or `waiting: 12 pages swapped out in 1 s`; with load 3.0 and no swap growth the turn starts

#### Scenario: check seats at 90% stop starts {#coding-loop/FR-1922/S2}
- **GIVEN** an idle machine and one seat `ci-a` of 64 CPUs at load 58
- **WHEN** a turn asks to start
- **THEN** it waits and status says `waiting: checks 91% busy on ci-a (load 58 of 64 CPUs)`; at load 40, at load 57, or with no seat answering, the turn starts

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

### Requirement: `coding-loop/FR-523` - the load bound reads the load net of steal, and a host may set it

The load that `coding-loop/FR-1922` compares with the machine's cores SHALL be the
one-minute load times the share of CPU time not in the steal column of
`/proc/stat` since the previous reading. A host without a steal column SHALL
read steal 0. `load_per_core` SHALL be one of the keys a host profile may
replace (`coding-loop/FR-140`); it no longer bounds a turn and stays the default of
the gate's route floor (`coding-loop/FR-723`).

#### Scenario: stolen time does not hold a turn {#coding-loop/FR-523/S1}
- **GIVEN** 16 cores, load 30, steal 0.4 and one running turn
- **WHEN** the loop ticks
- **THEN** the load read is 18, over the 16 cores, and status says `waiting: load 18 over 16 cores`; with steal 0.5 the load read is 15 and a turn starts

#### Scenario: the host profile sets the bound {#coding-loop/FR-523/S2}
- **GIVEN** a repository with `load_per_core: 2.0` and a host profile with `load_per_core: 3.0`
- **WHEN** the loop reads its config on that host
- **THEN** the config holds `load_per_core` 3.0, from the profile
