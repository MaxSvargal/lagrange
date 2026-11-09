## ADDED Requirements

### Requirement: `coding-loop/FR-254` - the runner can rotate the batch size between coder sessions

With `loop: [batch_rotate: true]` (default `false`) the runner SHALL give
each new coder session an arm in turn, `one` first: a session of arm
`one` SHALL hold one task, as with `batch_tasks: 1`, and a session of arm
`config` SHALL be batched under `loop: [batch_tasks:]` as without the
flag (`coding-loop/FR-051`). The `turn` and `closed` events of a session
SHALL carry its `arm`. `status` SHALL report per arm the closed tasks,
the tokens and the cost per closed task, the first-pass share and the
repair rounds per closed task, and SHALL say that the comparison is not
yet meaningful while an arm has fewer than 10 closed tasks. Without the
flag no event SHALL carry an arm and `status` SHALL report none.

#### Scenario: the arms alternate {#coding-loop/FR-254/S1}
- **GIVEN** `batch_rotate: true`, `batch_tasks: 6` and four overlapping tasks
- **WHEN** the loop runs the change
- **THEN** task 1.1 runs alone in a session of arm `one` and tasks 1.2 to 1.4 run in one session of arm `config`, and the `turn` and `closed` events of each carry that arm

#### Scenario: the flag is off {#coding-loop/FR-254/S2}
- **GIVEN** `batch_tasks: 6` and no `batch_rotate`
- **WHEN** the loop runs three overlapping tasks
- **THEN** one session runs them and no event carries an arm

#### Scenario: figures per arm {#coding-loop/FR-254/S3}
- **GIVEN** 12 closed tasks of arm `one` at 50000 tokens and 4 of arm `config` at 30000
- **WHEN** a person runs `status`
- **THEN** it shows both arms with their counts, tokens, cost, first-pass share and repair rounds per closed task

#### Scenario: a small arm is not yet meaningful {#coding-loop/FR-254/S4}
- **GIVEN** 12 closed tasks of arm `one` and 4 of arm `config`
- **WHEN** a person runs `status`
- **THEN** it says that arm `config` has 4 closed tasks and that the comparison is not yet meaningful, and says so for no arm with 10 or more
