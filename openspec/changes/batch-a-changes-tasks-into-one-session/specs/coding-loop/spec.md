## ADDED Requirements

### Requirement: `coding-loop/FR-347` - the tasks of one change share a coder session

When the next open task belongs to the change of the batch's first task,
the runner SHALL add it to the batch without the write-set condition of
`coding-loop/FR-051`, as long as the batch holds fewer than `loop:
[batch_tasks:]` tasks, the task runs on the batch's coder model entry and
the session's budget admits it (`coding-loop/FR-052`). Between tasks of
two changes the write-set condition SHALL still apply.

#### Scenario: two tasks of one change with disjoint write sets {#coding-loop/FR-347/S1}
- **GIVEN** a change whose tasks 1.1 and 1.2 name disjoint paths, on one model entry, with `batch_tasks: 6` and room in the session budget
- **WHEN** the runner closes 1.1 and picks 1.2
- **THEN** 1.2 runs in the same session and no `rotated` event is recorded

#### Scenario: the budget still rotates {#coding-loop/FR-347/S2}
- **GIVEN** the change of S1 and a session whose peak plus the estimate of 1.2 exceeds `session_tokens`
- **WHEN** the runner picks 1.2
- **THEN** a new session starts and the `rotated` event names the budget

#### Scenario: another change keeps the write-set rule {#coding-loop/FR-347/S3}
- **GIVEN** two changes in one line whose next tasks name disjoint paths
- **WHEN** the runner moves from the first change's last task to the second change's first task
- **THEN** a new session starts and the `rotated` event names the write set
