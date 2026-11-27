## ADDED Requirements

### Requirement: `coding-loop/FR-961` - a rehearsal record merges to the side that names the merged tree

The repository SHALL declare the `record` merge driver for
`openspec/changes/*/rehearsal.txt` and `openspec/changes/archive/*/rehearsal.txt`,
with the attribute `record-tree` naming `packages/lagrange_loop/lib`, and
`mix gatehouse.merge_driver` and the root `mix setup` SHALL register the
driver. When both sides of a merge rewrote one record, the driver SHALL
leave no conflict and SHALL keep the side whose `tree:` line names the
tree of the `record-tree` path the merge gives, and else the record of
`HEAD`. The driver SHALL write no `tree:` line of its own, so a record that
names another tree than the merged one stays stale for the
`loop.rehearsal` step and the rehearsal set of a train. Under a command
that names no other commit to the driver, it SHALL keep the record of
`HEAD`.

#### Scenario: the side that changed the loop keeps its record {#coding-loop/FR-961/S1}
- **GIVEN** a lane that changed the loop's lib and rehearsed the change on it, and a main that rehearsed the same change again on its unchanged lib
- **WHEN** main merges the lane
- **THEN** no conflict remains and the record is the lane's, naming the merged tree

#### Scenario: a moved main keeps its record {#coding-loop/FR-961/S2}
- **GIVEN** a main that changed the loop's lib and rehearsed the change, and a lane that rehearsed the same change on the old lib and left the lib alone
- **WHEN** either side merges the other
- **THEN** no conflict remains and the record is main's, naming the merged tree

#### Scenario: both sides changed the loop {#coding-loop/FR-961/S3}
- **GIVEN** a lane and a main that each changed the loop's lib and each rehearsed the same change
- **WHEN** main merges the lane
- **THEN** no conflict remains, the record is main's, and it names a tree other than the merged one

#### Scenario: the step judges the merged record by the merged tree {#coding-loop/FR-961/S4}
- **GIVEN** the repository's own `.gitattributes` lines for `rehearsal.txt`, and two trains rehearsing the same change on two branches
- **WHEN** the branches merge
- **THEN** `loop.rehearsal` passes the record when the merged lib is the one it names, and names the change for `mix lagrange.loop rehearse` when both sides changed the lib

#### Scenario: the install command registers the driver {#coding-loop/FR-961/S5}
- **GIVEN** a clone where `Gatehouse.MergeDrivers.register/2` ran, as `mix gatehouse.merge_driver` runs it
- **WHEN** git's config is read
- **THEN** `merge.record.driver` runs `priv/record_merge.exs` with `%O %A %B %P`, and the script exists
