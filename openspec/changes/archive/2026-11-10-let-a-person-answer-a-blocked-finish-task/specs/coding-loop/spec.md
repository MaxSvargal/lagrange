## MODIFIED Requirements

### Requirement: `coding-loop/FR-005` — a disputed contract parks its task, not the change

When the coder, or the restart's coder, files a change request as a file
under the change's `scr/`, with its evidence (a failing compile or test,
or a measured gain), the task's run SHALL wait with an ask naming the
request's file, and the loop SHALL go on with the next open task. `mix
lagrange.loop answer RUN` SHALL decide the ask and resume the same coder
session with the answer and the request's file. A finish repair task
that parks SHALL wait the same way, and the answer SHALL find it from the
loop's record of the repair when the change's `tasks.md` does not hold
it. The answer SHALL find the run's task before it resumes the run, and
a task it cannot find SHALL leave the run waiting.

#### Scenario: a change request {#coding-loop/FR-005/S1}
- **WHEN** the coder of task 2.1 files a change request and task 2.2 is open
- **THEN** 2.1 waits on a person and 2.2's run starts

#### Scenario: the answer {#coding-loop/FR-005/S2}
- **WHEN** a person answers 2.1's ask
- **THEN** 2.1's coder resumes its own session, and the answer is in its input

#### Scenario: a blocked finish repair takes the answer {#coding-loop/FR-005/S3}
- **GIVEN** a failing finish command and a repair task `finish-1` whose coder parks it as blocked
- **WHEN** the loop ends and a person answers `finish-1`'s ask
- **THEN** its run was waiting, its coder resumes its own session with the answer, and the run converges
