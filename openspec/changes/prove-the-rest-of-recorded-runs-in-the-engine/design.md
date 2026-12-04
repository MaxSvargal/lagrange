## Context

`engine/FR-622` covers each scenario of `agents/FR-420` and
`agents/FR-421` in the engine suite but two clauses. Both are proofs of
existing behaviour; no engine code is expected to change.

Reuse record: `recorded_run_modes_test.exs`, its `RecordedRuns`
support, `Lagrange.Engine.Executor.Recording.miss/2`. New: two tests.

## Decisions

### D1 A new requirement, not an edit of `engine/FR-614` or `FR-622`

`engine/FR-614` sits in an approved change and `engine/FR-622` in the
specs; both are fixed text. `engine/FR-624` adds the two clauses.

### D2 The prompt version as the miss's cause

The test replays with the stage's prompt version raised, the case
Axonn's S2 names, and expects `differs_in` to name the one component
the prompt feeds, whatever the executor calls it.

### D3 If a clause fails

Should either scenario fail on today's engine, the lane records the
failure in this change's tasks and fixes the engine under the same
task; `agents/FR-421` is the behaviour.

## Risks

None beyond D3.

## Open questions

None.
