## ADDED Requirements

### Requirement: `coding-loop/FR-12474` - the landing of finished lanes runs apart from the steward's pass

The loop host SHALL land the lanes of each repository the steward's policy names in a unit of its own, apart from the pass, one landing of a repository at a time, with a wall of hours and with a bounded wait for room in each step. `mix lagrange.loop steward --land --repo NAME` SHALL land the finished and the offered lanes of that repository and do nothing else, and SHALL land nothing where the steward is held or the policy does not name the repository. `mix lagrange.loop steward --no-land` SHALL do every duty of a pass but the landing. With neither, a pass SHALL land too. An outcome SHALL be written only to a report whose last line still names the commit that was offered.

#### Scenario: the pass and the landing keep to their own duties {#coding-loop/FR-12474/S1}
- **GIVEN** a finished lane and a lane that reported a failure
- **WHEN** the landing runs, and the pass runs without it
- **THEN** the landing ends the first lane's report and leaves the second, and the pass answers the second and ships nothing

#### Scenario: a lane handed back again during the landing {#coding-loop/FR-12474/S2}
- **GIVEN** a landing of a lane that runs
- **WHEN** the lane hands back a newer commit before the landing ends
- **THEN** the report still ends with the newer hand-back

#### Scenario: a second landing of the repository {#coding-loop/FR-12474/S3}
- **GIVEN** a landing that runs
- **WHEN** another landing of the same repository starts
- **THEN** it ends with exit 4, and the worktree of the first stays

#### Scenario: one repository by its name {#coding-loop/FR-12474/S4}
- **GIVEN** a policy with two repositories and a finished lane in the second
- **WHEN** the pass runs with `--no-land`, then the landing of the first, then of the second
- **THEN** only the last ends the lane's report, and no landing counts as a pass

#### Scenario: a held or unnamed repository {#coding-loop/FR-12474/S5}
- **GIVEN** a finished lane in a repository that is held, or that the policy does not name
- **WHEN** its landing runs
- **THEN** it says why nothing lands, and the report is unchanged

#### Scenario: the units of the host {#coding-loop/FR-12474/S6}
- **GIVEN** a converge of the loop host role with a steward
- **WHEN** the units are read
- **THEN** the pass has `--no-land`, and the landing's unit has the hold check, its own wall and wait, and a timer that counts from the end of the last landing

#### Scenario: a timer per repository {#coding-loop/FR-12474/S7}
- **GIVEN** a policy that names two repositories, one of them twice
- **WHEN** the role lists the landing timers
- **THEN** there is one for each repository

### Requirement: `coding-loop/FR-12475` - the host names the command that starts a lane

WHEN the steward starts a lane again and the lane has no `NAME.launch`, it SHALL run the program and arguments of `lane_launch` in the host profile, without a shell, with the lane's name as the last argument, in its checkout of the repository. WHEN neither is there, the program does not exist or it fails, the steward SHALL open one item that names the lane.

#### Scenario: the host's command {#coding-loop/FR-12475/S1}
- **GIVEN** a lane in conflict with no `NAME.launch`, and a profile whose `lane_launch` has a program and two arguments
- **WHEN** the steward relaunches the lane
- **THEN** the program ran once with the two arguments and the name of the lane, and no item was opened

#### Scenario: nothing to start the lane by {#coding-loop/FR-12475/S2}
- **GIVEN** such a lane, and a `lane_launch` whose program is missing, or none at all
- **WHEN** the steward relaunches the lane
- **THEN** one item names the lane and the cause

#### Scenario: the owner's row {#coding-loop/FR-12475/S3}
- **GIVEN** an owner's row with `lane_launch`, and one without
- **WHEN** the role writes the host profile
- **THEN** the first holds the list as it is, and the second has no such key

### Requirement: `coding-loop/FR-12476` - a wait for room before a red does not hide the red

WHEN the output of a landing names a lane red and the lines of that red say nothing of a busy host, the steward SHALL refuse that lane, though a step waited for room earlier. WHEN the lines of the red say that the host was busy, the steward SHALL refuse no lane.

#### Scenario: a red after a wait {#coding-loop/FR-12476/S1}
- **GIVEN** a landing whose first step waited for room and which then named a lane red for its compile
- **WHEN** the steward reads the output
- **THEN** the lane is refused with the compile's words

#### Scenario: a red that is the busy host {#coding-loop/FR-12476/S2}
- **GIVEN** a landing that names a lane red and says under it that the wait for room ran out
- **WHEN** the steward reads the output
- **THEN** the report of the lane is unchanged

## MODIFIED Requirements

### Requirement: `coding-loop/FR-12438` - the steward lands lanes in one batch by the command the repository has

A landing of the steward (`coding-loop/FR-12474`) SHALL land the finished lanes and the offered tips of working lanes (`coding-loop/FR-12414`) by one command, at most four of them at a time and the finished ones first. The command SHALL be `mix lagrange.ship` where the repository holds it, else `mix gatehouse.hotfix.land` with the remote `origin`, run in a worktree of its own that the landing removes, so the checkout of the steward stays as it is. The steward SHALL read from the output, for each lane, whether it landed, conflicted or was red, and SHALL treat a lane left out of a batch as refused while the others count as landed. WHEN the landing ends because another landing holds the repository or a check host has no room, the steward SHALL record nothing for the lanes it did not land, so the next landing offers them again. The mix of a loop host SHALL run both landing commands on the host itself, never on a check seat, whose clone cannot push.

#### Scenario: one landing takes the finished and the working lanes {#coding-loop/FR-12438/S1}
- **GIVEN** a finished lane and a working lane with a ticked task
- **WHEN** the steward passes and the landing reports the first as merged and landed and the second as conflicting
- **THEN** one landing was run for both, the finished lane's report ends with `LANDED` and the commit, and the working lane's tip is recorded as refused with the conflicting paths

#### Scenario: a busy host refuses no lane {#coding-loop/FR-12438/S2}
- **GIVEN** a finished lane and a working lane with a ticked task
- **WHEN** the landing ends because the host is busy, and the steward passes again
- **THEN** neither lane's report or offer changed after the first pass, no item was opened, and the second pass lands both

#### Scenario: a product lands by the platform's command {#coding-loop/FR-12438/S3}
- **GIVEN** a repository without `lagrange.ship`
- **WHEN** the steward lands two refs there
- **THEN** `mix gatehouse.hotfix.land --remote origin` runs once with both refs in a detached worktree at `origin/main`, which is gone afterwards, and the checkout of the steward is unchanged

#### Scenario: a landing runs on the loop host {#coding-loop/FR-12438/S4}
- **GIVEN** a loop host with a check seat
- **WHEN** `mix gatehouse.hotfix.land` or `mix lagrange.ship` is run there
- **THEN** the seat compiles the tree and the command runs on the host on that build

