## ADDED Requirements

### Requirement: `coding-loop/FR-10312` - a red the base already has is not the change's

When the finish gate of a change, or the gate of the merged tree at its landing, is red, the runner SHALL compare its failures with the base commit's: each failing step, and each failed test by its file and line, a test step standing for itself only when it named no failed test. A red whose every failure the base also has SHALL pass: the change lands, the runner records one `inherited_red` event naming the base commit and the shared failures, and keeps one open `red:SHA` item of the base for the orchestrator, the item of `coding-loop/FR-274`, as fix-forward work. Any other red SHALL stay the change's and go to its repair as before. A repair-main run's finish and landing follow the same rule.

#### Scenario: a red the base has lands {#coding-loop/FR-10312/S1}
- **GIVEN** a change whose finish gate fails `lint.comments`, and a base whose gate fails `lint.comments` too
- **WHEN** the runner grades the change
- **THEN** no repair runs, an `inherited_red` event names `lint.comments`, and the item `red:SHA` of the base is open

#### Scenario: a red the base lacks is repaired {#coding-loop/FR-10312/S2}
- **GIVEN** a change whose finish gate fails `lint.comments` once, and a green base
- **WHEN** the runner grades the change
- **THEN** no `inherited_red` event is recorded and a repair turn runs

#### Scenario: failures are steps and test ids {#coding-loop/FR-10312/S3}
- **GIVEN** a red with steps `affected` and `credo` and the failed test `a_test.exs:3`
- **WHEN** the base fails `credo` and `a_test.exs:3`
- **THEN** the shared failures are `credo` and `test:a_test.exs:3`; a failed test the base lacks shares none

### Requirement: `coding-loop/FR-10313` - the base's failures come from its recorded verdict, else one base run

The base's failures SHALL be those of the newest conclusive `gate_run` of the same gate on the base commit's tree in the last 14 days, recorded by another change's run or by a base run; a change's own run on that tree SHALL NOT count. With none, the runner SHALL grade the base once in a throwaway worktree on the gate's seat route and record it as a `gate_run` of task `base`, which later reads of the same base commit reuse.

#### Scenario: a recorded verdict is reused {#coding-loop/FR-10313/S1}
- **GIVEN** a `gate_run` of another change on the base's tree, red on `lint.comments`
- **WHEN** a change whose finish gate fails `lint.comments` is graded
- **THEN** the base is not run and an `inherited_red` event is recorded
