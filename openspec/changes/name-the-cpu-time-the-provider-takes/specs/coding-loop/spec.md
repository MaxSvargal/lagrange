## ADDED Requirements

### Requirement: `coding-loop/FR-12422` - an hour of CPU time the provider takes is one alert

Each health pass SHALL keep a reading of the host's stolen CPU ticks. When over `steal_percent` (15) of the ticks of the last `steal_minutes` (60) were stolen, the pass SHALL find `steal:HOST`, one alert, which says that the load is the provider's and not ours, gives the percent of that time and of the last ten minutes, and names each clock hour (UTC) of the last day over the bound with its percent. With readings of a shorter time it SHALL find nothing.

#### Scenario: a bad hour {#coding-loop/FR-12422/S1}
- **GIVEN** passes every ten minutes, 10% stolen for an hour and 23% for the next
- **WHEN** the last pass runs
- **THEN** one alert names the provider, 23.0% and the hour over the bound, and not the hour under it

#### Scenario: less, or not for an hour {#coding-loop/FR-12422/S2}
- **GIVEN** 23% stolen for 50 minutes, or for ten minutes after 12%
- **WHEN** the last pass runs
- **THEN** it finds nothing

## MODIFIED Requirements

### Requirement: `coding-loop/FR-523` - a stolen core is no free one, the load holds no turn, and a host may set the bound

The machine's reading (`Lagrange.Loop.HostProfile.reading/0`) SHALL carry the
steal share: the share of CPU time in the steal column of `/proc/stat` since
the previous reading. A host without a steal column SHALL read steal 0. A bound
per core SHALL be held on the cores that are left, the cores times one less the
steal share and at least one, against the load as it is read. The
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

#### Scenario: a stolen core is no free one {#coding-loop/FR-523/S3}
- **GIVEN** 64 cores, load 40, steal 0.5 and a bound of 1.0 per core
- **WHEN** the load is held against the bound
- **THEN** the bound is 32 and the load is over it; with steal 0 the bound is 64 and it is not. A gate route with a floor counts the same cores
