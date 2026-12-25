## ADDED Requirements

### Requirement: `coding-loop/FR-10146` - a red on a file the base removed parks the run and the base is merged

When one finding fails three times in a task's gate (`coding-loop/FR-006`) on a file the worktree's fork point holds and its base no longer does, the runner SHALL park the run with the ask `one finding failed three times: {FILE, MESSAGE}, on a file the base removed` instead of stalling it. The base-changed answer (`coding-loop/FR-797`) SHALL also answer a waiting run whose ask names, as `{"FILE", `, a file its branch's fork point holds and the base commit no longer does, while the base is not in its branch, with the text `The base BASE removed FILE at COMMIT, which this run's red names. The base is merged into the branch before this turn; go on with the task.`, once per base commit.

#### Scenario: a parked red on a removed file is answered {#coding-loop/FR-10146/S1}
- **GIVEN** a waiting run whose ask names `{".claude/skills/lagrange-lane-protocol/SKILL.md", "red"}` and a base commit that removes that file
- **WHEN** the watch's base-changed answer runs
- **THEN** the run is answered by `rule:base-changed` naming the removed file, and one `base_changed` event records the commit and the path

#### Scenario: a red on a file the base keeps is not {#coding-loop/FR-10146/S2}
- **GIVEN** the same run and a base commit that adds another file
- **WHEN** the answer runs
- **THEN** nothing is answered

### Requirement: `coding-loop/FR-10147` - no new turn starts while memory is short

On a host whose watch starts run units, the limit the watch's start decision obeys SHALL be at most the turns already in flight while `MemAvailable` is under 8192 MB, or while over 256 pages are swapped in and out in one second and `MemAvailable` is under 16384 MB (`coding-loop/FR-321` sizes the limit otherwise). An unreadable `/proc/meminfo` SHALL hold nothing.

#### Scenario: the hold follows the floor and the swap bound {#coding-loop/FR-10147/S1}
- **GIVEN** the readings of the table in the test (available, pages swapped in one second)
- **WHEN** the limit 6 with 2 in flight is read
- **THEN** it is 2 exactly where the floor or the swap bound holds, else 6

#### Scenario: an unreadable meminfo holds nothing {#coding-loop/FR-10147/S2}
- **WHEN** the meminfo file cannot be read
- **THEN** the limit stays 6

### Requirement: `coding-loop/FR-10148` - a lane's waiter never spins

The lane protocol SHALL tell a waiter to pause with `read -t 5 <> <(:)`, which blocks on an empty pipe, and never with `read -t 5 < /dev/zero`, which reads NUL bytes for the whole timeout at 100% of a core.

#### Scenario: the protocol names the blocking pause {#coding-loop/FR-10148/S1}
- **WHEN** the `lagrange-lane-protocol` skill is read
- **THEN** it gives `read -t 5 <> <(:)` as the pause and `read -t 5 < /dev/zero` as the bad one
