## ADDED Requirements

### Requirement: `testing/FR-1552` - the seat removes unused tagged images by age outside a keep list

When the seat's Docker disk is reclaimed, the pass SHALL list the images, remove each image that no container (running or stopped) uses, that is older than `docker: [image_min_age_h:]` (default 24 hours) and whose repository tag is neither named by a compose file under the repository roots nor listed in `docker: [keep_images:]`, and print one line per removed image with its tag and size. It SHALL NOT remove an image a container uses, an image younger than the age, or a kept tag, and SHALL NOT remove a volume or a container.

#### Scenario: an unused old tagged image is removed {#testing/FR-1552/S1}
- **GIVEN** images `a:latest` (48 h, no container), `b:latest` (48 h, used by a stopped container) and `c:latest` (2 h, no container)
- **WHEN** the pass runs
- **THEN** only `a:latest` is removed and one line names it with its size

#### Scenario: a compose-named image stays {#testing/FR-1552/S2}
- **GIVEN** `postgres:17` (72 h, no container) named by a compose file under a root
- **WHEN** the pass runs
- **THEN** no command removes it and the output names it as kept

### Requirement: `testing/FR-1553` - a clean pushed lane worktree with no live lane is finished

`Gatehouse.Worktrees.plan/1` SHALL judge `:remove` a lane worktree that is clean, whose head is on a remote branch (the base or not), that no process has as its working directory and whose lane has no live `claude -p` process, whether or not a report with a last line `DONE` or `FAILED` exists. It SHALL keep every other lane worktree and name the reason (dirty, unpushed, in use, lane live).

#### Scenario: an ended lane without a report line is removed {#testing/FR-1553/S1}
- **GIVEN** a clean worktree whose head is on `origin/salvage/x`, no process cwd, no live lane process, no report line
- **WHEN** `mix gatehouse.lanes.prune` runs
- **THEN** the worktree is removed

#### Scenario: a live or dirty lane stays {#testing/FR-1553/S2}
- **GIVEN** one worktree with a live `claude -p` for its lane and one with an untracked file
- **WHEN** `mix gatehouse.lanes.prune` runs
- **THEN** both stay and each line names its reason
