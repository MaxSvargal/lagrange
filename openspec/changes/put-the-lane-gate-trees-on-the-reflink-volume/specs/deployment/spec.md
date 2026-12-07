## ADDED Requirements

### Requirement: `deployment/FR-2212` - the lane-gate seats sit on the loop volume

With `lagrange_loop_volume` on, a converge SHALL move `lagrange_loop_lane_gate_dir` onto the loop volume under the
rules of any piece (not in use, room with headroom, bind-mounted back at its path, nothing copied twice), so the
seats' clones and the slots' gate trees share one reflink file system. A seat in use SHALL stay and be named.

#### Scenario: the seats directory moves while no seat runs {#deployment/FR-2212/S1}
- **GIVEN** a host whose `~/lane-gate` is on ext4 and no seat is running
- **WHEN** the converge runs with `lagrange_loop_volume` on
- **THEN** `lagrange-loop-volume` prints `changed:` for the directory and its files are readable at the same path

#### Scenario: a running seat stays {#deployment/FR-2212/S2}
- **GIVEN** a process holds a file under a seat's clone
- **WHEN** the converge runs
- **THEN** that seat prints `left:` with the process and its files are unchanged

### Requirement: `deployment/FR-2048` - a piece left on the old disk is alerted

A piece of the loop root that the volume move printed as `left:` SHALL open one health alert keyed by its path, naming
the holder or the reason, and the alert SHALL close when the piece is on the volume.

#### Scenario: a left piece alerts and closes {#deployment/FR-2048/S1}
- **GIVEN** `gates` is held by a process
- **WHEN** the health pass runs, and again after the holder exits and a converge moved it
- **THEN** the first pass holds one alert naming the piece and the holder, the second holds none
