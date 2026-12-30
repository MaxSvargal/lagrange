## ADDED Requirements

### Requirement: `coding-loop/FR-12441` - the steward starts a killed lane again

For each lane of its repository that the health probe lists as failed and whose line `Lagrange.Loop.Crashes.unit_class/2` calls a kill (a result `oom-kill` or `signal`), the steward's lane pass SHALL start the lane again by `NAME.launch` when the report's last marker is none or `NAME-RELAUNCHED`. It SHALL first end the report with `NAME-RELAUNCHED killed TIME`, so one kill starts a lane once, and SHALL add a pass to `NAME.task` that sends the lane on in the worktree it had, which it SHALL leave as it is. One pass SHALL start at most four lanes. A lane started again twice in the six hours before a kill, or whose start fails, SHALL open one orchestrator item `lane_killed:NAME` and end its report `NAME-FAILED-SEEN`. A start after a kill SHALL NOT count as the merge pass of a conflict.

#### Scenario: a killed lane is started once per kill {#coding-loop/FR-12441/S1}
- **GIVEN** a lane whose unit the OOM killer ended and whose report holds no marker
- **WHEN** the steward passes twice
- **THEN** the lane is started once, its worktree keeps its uncommitted work, and a later kill starts it once more

#### Scenario: a lane that keeps being killed goes to the orchestrator {#coding-loop/FR-12441/S2}
- **GIVEN** a lane started again twice in six hours
- **WHEN** it is killed a third time
- **THEN** it is not started, one item names it, and the next pass says nothing more

#### Scenario: a lane that ended is left alone {#coding-loop/FR-12441/S3}
- **GIVEN** a killed lane whose report ends in `READY`, `DONE` or `FAILED`, one that failed by its own exit code, and one of another repository
- **WHEN** the steward passes
- **THEN** none is started
