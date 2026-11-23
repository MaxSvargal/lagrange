## ADDED Requirements

### Requirement: `coding-loop/FR-660` - a task's tokens are predicted from similar finished tasks

`mix lagrange.loop estimate CHANGE` SHALL predict each open task's tokens as the median actual size of the seven finished tasks of the same kind (behaviour, no-behavior, person or measurement) that are nearest by, in order, the same package of the first file the task names, the smallest difference in the count of files it names, and the newest; it SHALL print each task's declared estimate, the prediction and the neighbours used, and SHALL print no prediction for a kind with fewer than five finished tasks. Each task run event SHALL record the prediction beside the estimate and the actual size.

#### Scenario: a prediction from history {#coding-loop/FR-660/S1}
- **GIVEN** a store with eight finished behaviour tasks in `packages/lagrange_loop` naming two files each, with actual sizes from 60000 to 90000 and median 75000, and an open behaviour task naming two files there marked `{tokens: 40000}`
- **WHEN** `mix lagrange.loop estimate x` runs
- **THEN** it prints 40000 declared, 75000 predicted and the seven neighbours

#### Scenario: thin history gives no prediction {#coding-loop/FR-660/S2}
- **GIVEN** a store with three finished person tasks
- **WHEN** an open person task is estimated
- **THEN** it prints no prediction and names the count of three

### Requirement: `coding-loop/FR-661` - a task predicted over half a session is flagged and rotates the session

The readiness check SHALL report a `warning` for a task whose prediction exceeds half of `session_tokens`, naming the prediction, the budget and `split this task`, and SHALL NOT refuse an approval for it. When the runner decides at a task boundary whether to start a new session (`coding-loop/FR-052`), it SHALL use the larger of the task's declared estimate and its prediction.

#### Scenario: a task too large for a session {#coding-loop/FR-661/S1}
- **GIVEN** `session_tokens: 220000` and a task predicted at 130000
- **WHEN** the readiness check reads the change
- **THEN** it reports a warning naming 130000, 220000 and `split this task`, and the approval goes on

#### Scenario: rotation uses the prediction {#coding-loop/FR-661/S2}
- **GIVEN** `session_tokens: 220000`, a session at peak 150000, and the next task marked `{tokens: 40000}` and predicted at 75000
- **WHEN** the current task closes
- **THEN** the next task starts in a new session
