## ADDED Requirements

### Requirement: `deployment/FR-370` - the loop host runs a lane's precommit in a seat of its own

The `loop_host` role SHALL install a lane-gate entry that takes a working tree over SSH as a git bundle against a commit the host's mirror holds, checks it out in a clone of its own, and runs the product's commit gate in a unit of `lagrange-runs.slice` (`deployment/FR-349`), never in `prepush.slice`. The entry SHALL refuse with exit status 75, naming the holders, when every lane-gate seat the role declares is taken or the host's idle cores are fewer than the role's floor. It SHALL stream the gate's output, return the gate's exit status and leave the clone without the lane's tree once the run ends. A second converge SHALL report no change.

#### Scenario: the entry and its seats are written once {#deployment/FR-370/S1}
- **GIVEN** a loop host row with two lane-gate seats
- **WHEN** the role converges twice
- **THEN** the entry and both seats' clones exist, and the second converge reports no change

#### Scenario: a lane's tree runs in the runs slice {#deployment/FR-370/S2}
- **GIVEN** a bundle of a tree with one uncommitted edit over a commit the mirror holds
- **WHEN** the entry runs it
- **THEN** the gate runs on that tree in a unit whose `Slice` is `lagrange-runs.slice`, its output is streamed, its exit status is returned, and the seat's clone no longer holds the edit afterwards

#### Scenario: full seats and a busy host refuse {#deployment/FR-370/S3}
- **GIVEN** both seats held, and again one seat free with fewer idle cores than the floor
- **WHEN** a third tree arrives
- **THEN** the entry exits 75 naming the holders, or the idle cores and the floor, and starts nothing

#### Scenario: an unknown base is refused {#deployment/FR-370/S4}
- **GIVEN** a bundle over a commit the mirror does not hold
- **WHEN** the entry receives it
- **THEN** it exits non-zero naming the missing commit and starts nothing
