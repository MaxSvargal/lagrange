## ADDED Requirements

### Requirement: `coding-loop/FR-938` - a closed task's outcome record carries its estimate and size

The `loop_outcome` record the loop writes for a closed task SHALL carry,
besides its token and wall figures, the task's declared `estimate` (its
`{tokens: N}`, or none), its measured `size` (the context the task added
to its session), and its change's `stream` and `level`.

#### Scenario: the outcome names estimate and size {#coding-loop/FR-938/S1}
- **GIVEN** a loop task with `{tokens: 30000}` in change `a` of stream `gates` and level `process`, closing after its session's context grew by 41 000 tokens
- **WHEN** the runner records the task closed
- **THEN** the `loop_outcome` record carries estimate 30000, size 41000, stream `gates` and level `process`

#### Scenario: a task with no estimate {#coding-loop/FR-938/S2}
- **GIVEN** a loop task with no `{tokens: N}` marker
- **WHEN** it closes
- **THEN** the `loop_outcome` record carries no estimate and still carries its size
