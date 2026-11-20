## ADDED Requirements

### Requirement: `testing/FR-1340` - a landing prunes the worktrees it landed

After a branch lands, the lander SHALL run the prune of
`testing/FR-1060` on the worktrees of the landed branches that this
checkout's repository lists, and print what it removed and the bytes
freed. A worktree it keeps keeps for the reason `testing/FR-1060`
names. A worktree on another seat is not reached: that seat prunes it
on its next `mix gatehouse.lane.new` (`testing/FR-1341`) or its daily
run (`testing/FR-1342`). A prune that fails or that git refuses SHALL
NOT change the landing's result.

#### Scenario: the landed lane's worktree goes {#testing/FR-1340/S1}
- **GIVEN** a clean lane worktree whose branch the lander lands on the base
- **WHEN** the landing finishes
- **THEN** the worktree directory and its branch are gone and the output names the path and the bytes freed

#### Scenario: an unclean landed worktree stays {#testing/FR-1340/S2}
- **GIVEN** a landed lane whose worktree holds an untracked file git does not ignore
- **WHEN** the landing finishes
- **THEN** the worktree and its file remain, the output names it with `unclean`, and the landing's result is success

#### Scenario: other worktrees are not touched by a landing {#testing/FR-1340/S3}
- **GIVEN** a finished worktree of an earlier landing whose branch is not in this landing
- **WHEN** the landing finishes
- **THEN** that worktree remains

### Requirement: `testing/FR-1341` - `mix gatehouse.lane.new` makes room first

When the free bytes of the volumes `Gatehouse.Disk.status/2` reads are
below the floor of the `prepush` kind, `mix gatehouse.lane.new` SHALL
run the prune of `testing/FR-1060` on every worktree of the repository
before it creates the lane, and print the bytes freed. When the room is
at or above the floor, or `GATEHOUSE_DISK_FLOOR=0`, or the reading
fails, it SHALL NOT prune. The lane is created in every case the
existing refusals of `testing/FR-1109` allow; a prune that frees
nothing does not refuse it.

#### Scenario: below the floor, finished worktrees go first {#testing/FR-1341/S1}
- **GIVEN** a disk reading below the prepush floor and a landed clean worktree
- **WHEN** `mix gatehouse.lane.new NAME` runs
- **THEN** the landed worktree is gone before the new lane's worktree exists, and the new lane is created

#### Scenario: above the floor, nothing is pruned {#testing/FR-1341/S2}
- **GIVEN** a disk reading above the floor and a landed clean worktree
- **WHEN** `mix gatehouse.lane.new NAME` runs
- **THEN** the landed worktree remains and the new lane is created

#### Scenario: nothing to prune still creates the lane {#testing/FR-1341/S3}
- **GIVEN** a disk reading below the floor and no finished worktree
- **WHEN** `mix gatehouse.lane.new NAME` runs
- **THEN** the lane is created and the output says that nothing was freed

### Requirement: `testing/FR-1342` - each seat prunes daily from an installed agent

`mix gatehouse.seat.install` SHALL add the main checkout of the current
repository to the seat's registry (`~/.config/lagrange/seat-repos`, one
absolute path per line, no duplicate) and, on macOS, write the user
LaunchAgent `dev.lagrange.seat.prune` that runs `mix gatehouse.seat.prune`
every day, with its standard output and error in
`~/Library/Logs/lagrange/seat-prune.log`, then load it. A second run
SHALL leave the registry, the plist and the loaded agent unchanged and
say so. `mix gatehouse.seat.prune` SHALL run `mix gatehouse.lanes.prune`
in each registered repository, skip with a logged line a path that no
longer is a repository, continue after a failure, and exit 0. Where the
seat is not macOS, `seat.install` SHALL register the repository, write no
plist and say that landing and `lane.new` prune there. The daily run
uses the prune of `testing/FR-1060`, so it SHALL never remove an
unclean, unmerged, locked or current worktree.

#### Scenario: install registers and writes the agent {#testing/FR-1342/S1}
- **GIVEN** a macOS seat with an empty home directory and one repository
- **WHEN** `mix gatehouse.seat.install` runs
- **THEN** the registry holds the repository's main checkout, the plist exists with the daily schedule and the log path, and the agent was loaded through `launchctl`

#### Scenario: a second install changes nothing {#testing/FR-1342/S2}
- **GIVEN** the seat after S1
- **WHEN** `mix gatehouse.seat.install` runs again, from a linked worktree of the same repository
- **THEN** the registry, the plist bytes and the `launchctl` calls are unchanged and the output says it was already installed

#### Scenario: the daily run prunes each registered repository and keeps what is not finished {#testing/FR-1342/S3}
- **GIVEN** two registered repositories, each with one landed clean worktree, one unclean landed worktree and one unmerged worktree, and a third registered path that does not exist
- **WHEN** `mix gatehouse.seat.prune` runs
- **THEN** the two landed clean worktrees are gone, the other four remain, the missing path is logged and skipped, and the exit status is 0

#### Scenario: a seat that is not macOS gets no plist {#testing/FR-1342/S4}
- **GIVEN** an OS other than macOS
- **WHEN** `mix gatehouse.seat.install` runs
- **THEN** the repository is registered, no plist is written, and the output names landing and `lane.new` as the pruning paths
