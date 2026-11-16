## ADDED Requirements

### Requirement: `testing/FR-1312` - lanes count the cores a weighted control group is owed

When the run's control group or one of its ancestors below the root sets a `cpu.weight`, the idle cores the lane runner reads under `testing/FR-1242` SHALL be the larger of the host's idle cores and the run's share less the cores its own group used over the last reading, rounded down. The share SHALL be the machine's cores split down each level from the root's child to the run's group: at each level the cores the parent is owed are divided among the group and its siblings that used CPU over the last reading in proportion to their weights, except that a sibling whose use is below its part keeps only its use, the rest divided again among the others the same way. The progress line SHALL give both figures, as `<n> idle cores (<m> owed)`. Without a weight on any such level the count SHALL be that of `testing/FR-1242`.

#### Scenario: a heavy slice on a busy host is owed most of it {#testing/FR-1312/S1}
- **GIVEN** a 16-core host at 0 idle cores, the run's group under `prepush.slice` of weight 1000 whose only busy sibling at any level is `app.slice` of weight 100, the run's group using 2 cores, and memory for 10 lanes
- **WHEN** the lane runner reads the idle cores
- **THEN** it reads 12, as 16 times 1000 over 1100 is 14.5 less 2 used, and the progress line reads `0 idle cores (12 owed)`

#### Scenario: an idle sibling does not shrink the share {#testing/FR-1312/S2}
- **GIVEN** the host of S1 where `app.slice` used no CPU over the last reading and the host shows 13 idle cores
- **WHEN** the lane runner reads the idle cores
- **THEN** it reads 14, as the share is all 16 cores less 2 used

#### Scenario: no weight keeps the host reading {#testing/FR-1312/S3}
- **GIVEN** a run whose control groups set no `cpu.weight`, on a host with 3 idle cores
- **WHEN** the lane runner reads the idle cores
- **THEN** it reads 3, as under `testing/FR-1242`

#### Scenario: memory still binds {#testing/FR-1312/S4}
- **GIVEN** the host of S1 with room under the slice's `memory.high` for 4 lanes
- **WHEN** lanes are admitted
- **THEN** 4 run and the rest wait, naming memory as the bound

#### Scenario: a heavy sibling using a sliver keeps only its use {#testing/FR-1312/S5}
- **GIVEN** the host of S1 where `tunnel.slice` beside `user.slice` at the root's child level has weight 10000 and used 0.5 cores over the last reading
- **WHEN** the lane runner reads the idle cores
- **THEN** it reads 12, as `tunnel.slice` keeps its 0.5 cores, `user.slice` is owed the other 15.5 and the run's slice 15.5 times 1000 over 1100 is 14.09 of them, less 2 used

### Requirement: `testing/FR-1313` - other steps yield the CPU while suite lanes run

While a gate's `affected` step has a lane running or waiting, each process another step of that gate starts SHALL run at a niceness of 10 or more, and a process a step starts when no lane runs or waits SHALL keep the gate's niceness. Lanes SHALL keep the gate's niceness.

#### Scenario: a static step beside waiting lanes {#testing/FR-1313/S1}
- **GIVEN** an `affected` step with two lanes running and one waiting
- **WHEN** `sobelow` starts its scan
- **THEN** the scan's process runs at niceness 10 and the lanes at the gate's niceness

#### Scenario: a static step alone {#testing/FR-1313/S2}
- **GIVEN** a gate whose `affected` step has not started
- **WHEN** `sobelow` starts its scan
- **THEN** the scan's process runs at the gate's niceness
