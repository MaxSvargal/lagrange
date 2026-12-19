## ADDED Requirements

### Requirement: `coding-loop/FR-10309` - each verified task lands through the land queue

When a task converges in a code run that lands and its task gate passed, the
runner SHALL pin the task's head as a ref of its own, enqueue that ref in the
land queue with its change and task, record a `task_land_queued` event and go
on with the run's next task without waiting for the landing, whether or not a
later task of the same change follows in the run. The queue SHALL grade the
merged tree with the finish gate and record `task_landed` with the task, the
merge and the base. Before the run's next task of the same change, the runner
SHALL rebase the run's branch on the base once the base holds a landed task
of it. A task landing that fails SHALL be recorded as `task_land_failed`, SHALL
NOT change the task's outcome, and the next landing of the branch carries the
task. This replaces the condition of `coding-loop/FR-10175` that holds a task
while a later task of its change follows in the run.

#### Scenario: two tasks of one change in one run {#coding-loop/FR-10309/S1}
- **GIVEN** a change with tasks 1.1 and 1.2, both run by one code run that lands
- **WHEN** 1.1 converges and then 1.2 converges
- **THEN** the base holds 1.1's commit before 1.2's landing, there are two `task_landed` events naming 1.1 and 1.2, and 1.2's merge carries none of 1.1's commits again

#### Scenario: a returned task landing {#coding-loop/FR-10309/S2}
- **GIVEN** a converged task 1.1 whose queue entry the finish gate returns
- **WHEN** task 1.2 of the same change converges and lands
- **THEN** 1.1 stays converged with one `task_land_failed` event, and the base holds both tasks' commits after 1.2's landing

### Requirement: `coding-loop/FR-10310` - the change archives when its last task lands

The finish of `coding-loop/FR-020` (finish gate, review, archive, landing)
SHALL run once per change, after its last open task converges. The review
SHALL read the change's diff from the base its first `task_landed` event
names, so landed and unlanded tasks are reviewed together. A change whose
tasks all landed SHALL land its archive commit alone.

#### Scenario: the last task finishes the change {#coding-loop/FR-10310/S1}
- **GIVEN** a change with tasks 1.1 and 1.2 where 1.1 has landed
- **WHEN** 1.2 converges
- **THEN** the review's diff holds the commits of 1.1 and 1.2, and the change is archived on the base after its landing

### Requirement: `coding-loop/FR-10311` - what lands whole

A task SHALL NOT land alone, and SHALL land with its change's finish, when its
change's `.openspec.yaml` says `land: whole` or `migration: tests`, or when its
diff touches its change's `proposed/contract.yaml` or `contract.yaml`. Tasks
whose lines carry `{land: with ID}` naming each other SHALL form one group
that lands as one queue entry once its last task converges. `land` SHALL be a
known metadata key of `verification/FR-1271` with the one value `whole`.

#### Scenario: a change marked whole {#coding-loop/FR-10311/S1}
- **GIVEN** a change with `land: whole` and tasks 1.1 and 1.2
- **WHEN** 1.1 converges
- **THEN** no queue entry names 1.1, and both tasks land with the change's finish

#### Scenario: a migration group {#coding-loop/FR-10311/S2}
- **GIVEN** tasks 2.1 and 2.2 marked `{land: with 2.2}` and `{land: with 2.1}`
- **WHEN** 2.1 converges, then 2.2 converges
- **THEN** no entry is queued after 2.1, and one entry holding both lands after 2.2

#### Scenario: a contract file {#coding-loop/FR-10311/S3}
- **GIVEN** a task whose diff touches its change's `proposed/contract.yaml`
- **WHEN** it converges
- **THEN** it is not queued and lands with the change's finish
