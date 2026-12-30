## ADDED Requirements

### Requirement: `coding-loop/FR-12472` - the steward starts a lane that lost the model again

For each lane of its repository whose agent's record `NAME.jsonl` ends in a result with the terminal reason `api_error`, written between two minutes and one day ago, the steward's lane pass SHALL start the lane again as `coding-loop/FR-12441` does after a kill, when the report's last marker is none or `NAME-RELAUNCHED`. The marker SHALL be `NAME-RELAUNCHED cut TIME`, TIME being the record's last change, so one cut starts a lane once. It SHALL start such a lane only when the model's API answers the steward's account. While it does not, the pass SHALL write no marker, spend no start and keep one orchestrator item `lanes_cut` that names the lanes, which it SHALL close once the API answers. Starts after a kill and after a cut SHALL count together: a lane started twice in the six hours before, or whose start fails, SHALL open one orchestrator item `lane_cut:NAME` and end its report `NAME-FAILED-SEEN`.

#### Scenario: a cut lane goes on in its worktree {#coding-loop/FR-12472/S1}
- **GIVEN** a lane whose agent's record ends in a lost connection and whose report holds no marker
- **WHEN** the steward passes twice while the model answers
- **THEN** the lane is started once with no item, its worktree keeps its uncommitted work, and a later cut starts it once more

#### Scenario: the model does not answer yet {#coding-loop/FR-12472/S2}
- **GIVEN** two cut lanes and an API that does not answer
- **WHEN** the steward passes three times, and once more after the API answers
- **THEN** the first three passes start nothing, write no marker and keep one item that names both lanes, and the last starts both and closes it

#### Scenario: a lane that keeps being cut goes to the orchestrator {#coding-loop/FR-12472/S3}
- **GIVEN** a lane started again twice in six hours, once after a kill and once after a cut
- **WHEN** it is cut again
- **THEN** it is not started, one item names it and the reason, and the next pass says nothing more

#### Scenario: a lane that ended or works is left alone {#coding-loop/FR-12472/S4}
- **GIVEN** cut lanes whose report ends in `READY` or `LANDED`, one of another repository, one cut half a minute and one over a day ago, and lanes whose record ends in success or in the middle of a turn
- **WHEN** the steward passes
- **THEN** none is started and the API is not asked
